class_name ZoneManager
extends RefCounted

## Owns CR zone lists. `move()` retires the old object id (CR 400.7).

var _state_ref: WeakRef
var _shared: Dictionary = {}
var _player_zones: Array = []
## Optional: Callable(obj) -> {power, toughness} read just before a permanent leaves (last known information).
var lki_fn: Callable = Callable()
var instead_fn: Callable = Callable()
## Optional: Callable(obj, counter_name, n) -> int, the replacement statics that change how many counters a permanent enters
## with (Doubling Season, Hardened Scales: RulesEngine.counters_to_put). Without it, `n`.
var counter_fn: Callable = Callable()
## RulesEngine.amount_now(source, amount): an amount said in words, now.
var amount_fn: Callable = Callable()
## RulesEngine.shuffle_library(player_id), for "shuffle it into its owner's library instead".
var shuffle_fn: Callable = Callable()
## RulesEngine.can_be_sacrificed(obj): "~ can't be sacrificed."
var sacrifice_fn: Callable = Callable()
## RulesEngine.can_untap(obj): "~ can't become untapped."
var untap_fn: Callable = Callable()

const AttachEffects := preload("res://engine/abilities/attach_effects.gd")
const RuleWords := preload("res://engine/cards/rule_words.gd")
const InsteadRules := preload("res://engine/replacement/instead_rules.gd")


static func is_shared(zone_id: int) -> bool:
	return zone_id == EngineEnums.ZoneId.BATTLEFIELD or zone_id == EngineEnums.ZoneId.STACK


func bind(state: GameState) -> void:
	_state_ref = weakref(state)


func setup(player_count: int) -> void:
	_shared = {}
	_player_zones = []
	_shared[EngineEnums.ZoneId.BATTLEFIELD] = _make(
		EngineEnums.ZoneId.BATTLEFIELD, EngineIds.NONE, true
	)
	_shared[EngineEnums.ZoneId.STACK] = _make(
		EngineEnums.ZoneId.STACK, EngineIds.NONE, true
	)
	for p in player_count:
		var d := {}
		d[EngineEnums.ZoneId.LIBRARY] = _make(EngineEnums.ZoneId.LIBRARY, p, true)
		d[EngineEnums.ZoneId.HAND] = _make(EngineEnums.ZoneId.HAND, p, false)
		d[EngineEnums.ZoneId.GRAVEYARD] = _make(EngineEnums.ZoneId.GRAVEYARD, p, true)
		d[EngineEnums.ZoneId.EXILE] = _make(EngineEnums.ZoneId.EXILE, p, false)
		d[EngineEnums.ZoneId.COMMAND] = _make(EngineEnums.ZoneId.COMMAND, p, false)
		_player_zones.append(d)


func get_zone(zone_id: int, player_id: int = EngineIds.NONE) -> Zone:
	if is_shared(zone_id):
		return _shared.get(zone_id) as Zone
	if player_id < 0 or player_id >= _player_zones.size():
		return null
	return _player_zones[player_id].get(zone_id) as Zone


func create(owner_id: int, zone_id: int, opts: Dictionary = {}) -> GameObject:
	var gs := _gs()
	if gs == null:
		return null
	if owner_id < 0 or owner_id >= gs.players.size():
		return null
	var zone := get_zone(zone_id, owner_id)
	if zone == null:
		return null
	var obj := GameObject.new()
	obj.object_id = gs.next_object_id
	gs.next_object_id += 1
	obj.owner_id = owner_id
	obj.controller_id = int(opts.get("controller_id", owner_id))
	obj.zone = zone_id
	obj.definition = opts.get("definition", null)
	obj.timestamp = gs.next_timestamp
	gs.next_timestamp += 1
	obj.linked_from = EngineIds.NONE
	obj.instance_uuid = str(opts.get("instance_uuid", ""))
	if obj.instance_uuid == "":
		obj.instance_uuid = "o%d" % obj.object_id
	obj.face_id = int(opts.get("face_id", 0))
	obj.is_token = bool(opts.get("is_token", false))
	if obj.is_token and zone_id == EngineEnums.ZoneId.BATTLEFIELD and obj.controller_id >= 0 and obj.controller_id < gs.players.size():
		gs.players[obj.controller_id].turn_facts["tokens"] = int(gs.players[obj.controller_id].turn_facts.get("tokens", 0)) + 1
	obj.is_commander = bool(opts.get("is_commander", false))
	var pr: Variant = opts.get("printing", {})
	obj.printing = (pr as Dictionary).duplicate() if pr is Dictionary else {}
	obj.tapped = bool(opts.get("tapped", false))
	if zone_id == EngineEnums.ZoneId.BATTLEFIELD and not opts.has("tapped"):
		obj.tapped = _etb_tapped(obj.definition, owner_id)
	obj.summoned_this_turn = bool(opts.get(
		"summoned_this_turn", zone_id == EngineEnums.ZoneId.BATTLEFIELD
	))
	obj.damage_marked = int(opts.get("damage_marked", 0))
	var counters = opts.get("counters", {})
	obj.counters = counters if counters is Dictionary else {}
	obj.game = weakref(gs)
	gs.objects[obj.object_id] = obj
	_insert(zone, obj.object_id)
	_add_commander_id(obj)
	if zone_id == EngineEnums.ZoneId.BATTLEFIELD:
		_on_enter(gs, obj)
	return obj


## What a permanent has as it enters (CR 614.12-style "enters with"): a planeswalker's loyalty counters
## (CR 306.5b), an impending permanent's time counters (CR 702.176a), and the count of nonland permanents
## that entered under each player's control this turn (celebration).
func _on_enter(gs: GameState, obj: GameObject) -> void:
	obj.entered_turn = gs.turn_number
	if not (obj.definition is CardDefinition):
		return
	_enter_as_copy(gs, obj)
	_enter_choose_player(gs, obj)
	gs.entered_this_turn.append({"obj": obj, "controller": obj.controller_id})
	var def := obj.definition as CardDefinition
	## (CR 122.6: entering with counters is putting counters on it, so Doubling Season and the like apply)
	if def.type_line.contains("Planeswalker") and not obj.counters.has("loyalty") and not obj.face_down:
		obj.counters["loyalty"] = _entering_counters(obj, "loyalty", int(def.loyalty) if def.loyalty.is_valid_int() else 0)
	if obj.cast_mode == "impending" and def.kw().has("impending"):
		obj.counters["time"] = _entering_counters(obj, "time", int(def.kw().impending.n))
	if not def.is_land() and obj.controller_id >= 0 and obj.controller_id < gs.players.size():
		gs.players[obj.controller_id].nonland_entered_this_turn += 1
	_enters_with_extra(gs, obj)
	var how := RuleWords.enters_how(gs, obj)
	if how >= 0:
		obj.tapped = how == 1
		if how == 0:
			obj.marks["entered untapped"] = true
	## "~ enters prepared." (CR 722.3a)
	if def.prepare_spell != null and not obj.face_down:
		for pab in def.abilities:
			if pab is Ability and (pab as Ability).kind == &"STATIC" and (pab as Ability).static_spec.has("enters_prepared"):
				prepare(obj)
	for c in enters_with_counters(def):
		var add_n: int = obj.x_paid if bool(c.get("x", false)) else int(c.n)
		obj.counters[str(c.name)] = int(obj.counters.get(str(c.name), 0)) + _entering_counters(obj, str(c.name), add_n)
	## "~ escapes with two +1/+1 counters on it." (CR 702.138c: as it enters, if it escaped)
	if obj.cast_mode == "escape":
		var esc := RegEx.create_from_string("(?im)^~ escapes with (a|an|one|two|three|four|five|\\d+) (\\+1/\\+1|[a-z]+) counters? on it\\.?$").search(OracleIr.normalize(def))
		if esc != null:
			var en := OracleIr._num(esc.get_string(1)) if not (esc.get_string(1).to_lower() in ["a", "an"]) else 1
			obj.counters[esc.get_string(2).to_lower()] = int(obj.counters.get(esc.get_string(2).to_lower(), 0)) + _entering_counters(obj, esc.get_string(2).to_lower(), en)


## "As ~ enters, choose an opponent." / "... choose a player." (True-Name Nemesis, Black Vise; CR 614.12): the pick made as its
## spell resolved (marks.chosen_player_pick), else an opponent — the one with the most life.
static func choose_player_spec(def: CardDefinition) -> Dictionary:
	if def == null:
		return {}
	for ab in def.abilities:
		if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).static_spec.has("choose_player"):
			return (ab as Ability).static_spec["choose_player"] as Dictionary
	return {}


func _enter_choose_player(gs: GameState, obj: GameObject) -> void:
	var spec := choose_player_spec(obj.definition as CardDefinition)
	if spec.is_empty():
		return
	if obj.marks.has("chosen_player_pick"):
		var pick := int(obj.marks["chosen_player_pick"])
		obj.marks.erase("chosen_player_pick")
		if pick >= 0 and pick < gs.players.size() and not gs.players[pick].lost and not (bool(spec.get("opponent", false)) and pick == obj.controller_id):
			obj.chosen_player = pick
			return
	var best := -1
	for p in gs.players:
		if p.lost or p.player_id == obj.controller_id:
			continue
		if best < 0 or p.life > gs.players[best].life:
			best = p.player_id
	obj.chosen_player = best


## "You may have ~ enter as a copy of any creature on the battlefield[, except ...]" (Clone): the static's spec, or {}.
static func enter_copy_spec(def: CardDefinition) -> Dictionary:
	if def == null:
		return {}
	for ab in def.abilities:
		if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).static_spec.has("enter_as_copy"):
			return (ab as Ability).static_spec["enter_as_copy"] as Dictionary
	return {}


## The permanents `entering` could enter as a copy of, best first (highest mana value, then power): what the bot picks.
func copy_candidates(gs: GameState, entering: GameObject, spec: Dictionary) -> Array:
	var out: Array = []
	var bf := get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.object_id == entering.object_id or o.face_down or not (o.definition is CardDefinition):
			continue
		if not Query._matches(o, entering, spec.get("query", {}) as Dictionary):
			continue
		out.append(o)
	out.sort_custom(func(a: GameObject, b: GameObject) -> bool:
		var da := a.definition as CardDefinition
		var db := b.definition as CardDefinition
		if da.cmc != db.cmc:
			return da.cmc > db.cmc
		return int(da.power) > int(db.power) if da.power.is_valid_int() and db.power.is_valid_int() else false)
	return out


## Clone (CR 707.2, 614.1c): it enters as a copy of the chosen permanent, with the line's exceptions (CR 707.9). The choice
## made as its spell resolved is in marks.enter_copy_of (0 = chose not to copy); otherwise the best candidate is taken.
func _enter_as_copy(gs: GameState, obj: GameObject) -> void:
	if obj.face_down or obj.printed_def != null:
		return
	var own := obj.definition as CardDefinition
	var spec := enter_copy_spec(own)
	if spec.is_empty():
		return
	var chosen: GameObject = null
	if obj.marks.has("enter_copy_of"):
		var pick := int(obj.marks["enter_copy_of"])
		obj.marks.erase("enter_copy_of")
		if pick <= 0:
			return
		chosen = gs.objects.get(pick)
		if chosen != null and (chosen.zone != EngineEnums.ZoneId.BATTLEFIELD or not Query._matches(chosen, obj, spec.get("query", {}) as Dictionary)):
			chosen = null
	if chosen == null:
		var cands := copy_candidates(gs, obj, spec)
		if cands.is_empty():
			return
		chosen = cands[0]
	## (a copy of a copy copies the copied values, CR 707.3)
	var copy := (chosen.definition as CardDefinition).copy_def()
	apply_copy_exceptions(copy, spec)
	obj.printed_def = own
	obj.definition = copy
	if spec.has("plus_counters"):
		var pc: Variant = spec["plus_counters"]
		var n := obj.x_paid if str(pc) == "X" else int(pc)
		if n > 0:
			obj.counters["+1/+1"] = int(obj.counters.get("+1/+1", 0)) + _entering_counters(obj, "+1/+1", n)
	gs.log.append(EngineEnums.EventType.NOTE, obj.controller_id, {"text": "%s enters as a copy of %s." % [own.name, copy.name]})


## The "except ..." part of a copying effect, applied to the copied values (CR 707.9; the keys are OracleIr._copy_exceptions'). They
## become copiable values themselves (CR 707.9b).
static func apply_copy_exceptions(copy: CardDefinition, spec: Dictionary) -> void:
	var tl := copy.type_line
	var dash := tl.find(" — ")
	var main_part := tl if dash < 0 else tl.substr(0, dash)
	var sub_part := "" if dash < 0 else tl.substr(dash + 3)
	if spec.has("name"):
		copy.name = str(spec["name"])
	if bool(spec.get("not_legendary", false)):
		main_part = main_part.replace("Legendary ", "")
	if bool(spec.get("legendary", false)) and not main_part.contains("Legendary"):
		main_part = "Legendary " + main_part
	if spec.has("only_types"):
		## "It's an artifact": those are its card types now; supertypes stay, and so do the subtypes that go with a type it keeps (CR 205.1a).
		var keep: Array = []
		for w in main_part.split(" ", false):
			if str(w) in ["Legendary", "Basic", "Snow", "World", "Token"]:
				keep.append(str(w))
		var only: Array = spec["only_types"]
		main_part = " ".join(PackedStringArray(keep + only))
		if not only.has("Creature"):
			var left: Array = []
			for st0 in sub_part.split(" ", false):
				if not SubtypeDb.is_creature_type(str(st0)):
					left.append(str(st0))
			sub_part = " ".join(PackedStringArray(left))
	for t in spec.get("add_types", []):
		if not main_part.contains(str(t)):
			## Card types go before "Creature" (an "Artifact Creature"), after any supertypes.
			var ci := main_part.find("Creature")
			main_part = (main_part.substr(0, ci) + str(t) + " " + main_part.substr(ci)) if ci >= 0 else (main_part + " " + str(t))
	if spec.has("creature_types"):
		var others: Array = []
		for st1 in sub_part.replace("Time Lord", "").split(" ", false):
			if not SubtypeDb.is_creature_type(str(st1)):
				others.append(str(st1))
		sub_part = " ".join(PackedStringArray(others + (spec["creature_types"] as Array)))
	for st in spec.get("add_subtypes", []):
		if not (" " + sub_part + " ").contains(" %s " % str(st)):
			sub_part = (sub_part + " " + str(st)).strip_edges()
	copy.type_line = main_part if sub_part == "" else "%s — %s" % [main_part, sub_part]
	if spec.has("set_colors"):
		copy.colors.clear()
		for c in spec["set_colors"]:
			copy.colors.append(str(c))
	for c2 in spec.get("add_colors", []):
		if not copy.colors.has(str(c2)):
			copy.colors.append(str(c2))
	if bool(spec.get("no_mana_cost", false)):
		copy.mana_cost = ""
		copy.cmc = 0
	for k in spec.get("add_keywords", []):
		if not copy.keywords.has(str(k)):
			copy.keywords.append(str(k))
	if spec.has("base_pt"):
		copy.power = str((spec["base_pt"] as Array)[0])
		copy.toughness = str((spec["base_pt"] as Array)[1])
	var rules: Array = spec.get("rules", [])
	if not rules.is_empty():
		## The quoted abilities are read like any line of the card.
		var extra := CardDefinition.new()
		extra.name = copy.name
		extra.type_line = copy.type_line
		extra.oracle_text = "\n".join(PackedStringArray(rules)).replace("~", "this permanent")
		copy.oracle_text = (copy.oracle_text + "\n" + extra.oracle_text).strip_edges()
		copy.abilities.append_array(OracleIr.translate_permanent(extra))


func _entering_counters(obj: GameObject, counter_name: String, n: int) -> int:
	if n <= 0 or not counter_fn.is_valid():
		return n
	return int(counter_fn.call(obj, counter_name, n))


## Sacrificing a permanent (CR 701.21): it goes to its owner's graveyard, marked so that "whenever you sacrifice ..." and "if you
## sacrificed a permanent this turn" see it. Every sacrifice goes through here; anything not on the battlefield can't be sacrificed.
func sacrifice(object_id: int) -> GameObject:
	var gs := _gs()
	var obj: GameObject = gs.objects.get(object_id) if gs != null else null
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return null
	## "~ can't be sacrificed." (CR 701.21: an impossible action doesn't happen, CR 101.3)
	if sacrifice_fn.is_valid() and not bool(sacrifice_fn.call(obj)):
		return null
	obj.marks["sacrificed"] = true
	return move(object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)


## (`dest_owner` is who controls it on the battlefield or the stack; -1 leaves that as it was. Player 0 is a player, not "nobody".)
func move(object_id: int, dest_zone: int, dest_owner: int = -1, skip_replacement: bool = false) -> GameObject:
	var gs := _gs()
	if gs == null or not gs.objects.has(object_id):
		return null
	var old: GameObject = gs.objects[object_id]
	## Finality counter (CR 122.1g): a permanent with one that would go to a graveyard from the battlefield is exiled instead.
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.BATTLEFIELD and int(old.counters.get("finality", 0)) > 0:
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If that creature would die this turn, exile it instead." (Fiery Intervention, Magma Jet-style riders)
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.BATTLEFIELD \
			and (int(old.marks.get("exile_if_dies_turn", -1)) == gs.turn_number or old.marks.has("exile if it would die")):
		dest_zone = EngineEnums.ZoneId.EXILE
	## Kalitas: "If a nontoken creature an opponent controls would die, instead exile that card and create a 2/2 black Zombie token."
	var replaced_by: GameObject = null
	var replaced_spec: Dictionary = {}
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.BATTLEFIELD and not old.is_token \
			and old.definition is CardDefinition and (old.definition as CardDefinition).is_creature():
		var hit := _death_replacer(gs, old)
		if hit != null:
			replaced_by = hit
			for ab in (hit.definition as CardDefinition).abilities:
				if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).speaks(hit, "dies_exile_make_token"):
					replaced_spec = (ab as Ability).static_spec["dies_exile_make_token"]
			dest_zone = EngineEnums.ZoneId.EXILE
	## "If a creature an opponent controls would die, exile it instead." (Vren, the Relentless; Rest in Peace-style for creatures,
	## CR 614.6) on any permanent whose query matches the dying creature.
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.BATTLEFIELD and _dies_exiled(gs, old):
		dest_zone = EngineEnums.ZoneId.EXILE
	var instead := {}
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone != EngineEnums.ZoneId.GRAVEYARD:
		instead = InsteadRules.on_the_way(gs, old)
		if not instead.is_empty():
			dest_zone = InsteadRules.ZONES[str(instead["rule"]["to"])]
	## Unearth (CR 702.84a) and disturb / warp-style "exile it instead": leaving for anywhere but exile, it's exiled.
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and dest_zone != EngineEnums.ZoneId.EXILE and (old.unearthed or bool(old.marks.get("exile if it would leave", false))):
		dest_zone = EngineEnums.ZoneId.EXILE
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and bool(old.marks.get("exile instead of graveyard", false)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If that spell would be put into a graveyard, exile it instead.": only the spell, not the permanent it becomes
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.STACK and bool(old.marks.get("spell goes to exile", false)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If ~ would be put into a graveyard from anywhere, exile it instead." (the back of a disturb card; CR 614.6)
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.definition is CardDefinition and not old.face_down \
			and (old.definition as CardDefinition).oracle_text.contains("would be put into a graveyard from anywhere, exile it instead") \
			and not (old.zone == EngineEnums.ZoneId.BATTLEFIELD and gs.layers != null and gs.layers.loses_abilities(gs, old)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead." (Darksteel
	## Colossus, Progenitus; CR 614.1a)
	var shuffle_in := false
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone != EngineEnums.ZoneId.GRAVEYARD and old.definition is CardDefinition \
			and OracleIr.normalize(old.definition as CardDefinition).to_lower().contains("if ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead"):
		dest_zone = EngineEnums.ZoneId.LIBRARY
		shuffle_in = true
	if not skip_replacement and gs.replacement != null and gs.replacement.has_method("rewrite"):
		var rewritten: int = gs.replacement.rewrite(gs, old, dest_zone)
		if rewritten < 0:
			return null
		dest_zone = rewritten
	var src := get_zone(old.zone, old.owner_id)
	## A card goes to its owner's hand, library, graveyard and exile, whoever moves it (CR 400.3).
	var dest_player := dest_owner if is_shared(dest_zone) else old.owner_id
	var dst := get_zone(dest_zone, dest_player)
	if src == null or dst == null:
		return null
	if old.zone == dest_zone and src == dst:
		return old
	## An Aura with nothing it could be put on doesn't enter (CR 303.4g).
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.zone != EngineEnums.ZoneId.STACK and not gs.entering_face_down \
			and not AttachEffects.has_home(gs, old, dest_owner):
		return null
	## (as it last was on the battlefield, still counting itself and what's attached to it, CR 603.10a)
	var last_known := _last_known(old)
	src.object_ids.erase(object_id)
	_detach_from_hosts(object_id)
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD:
		_note_left_battlefield(gs, old, dest_zone)
	## Descend (CR 701.58): a permanent card was put into its owner's graveyard from anywhere this turn.
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and not old.is_token and not old.spell_copy and old.definition is CardDefinition \
			and (old.definition as CardDefinition).is_permanent_type() and dest_player >= 0 and dest_player < gs.players.size():
		gs.players[dest_player].descended_this_turn = true
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and not old.is_token and not old.spell_copy and dest_player >= 0 and dest_player < gs.players.size():
		gs.players[dest_player].graveyard_cards_turn += 1
	_drop_commander_id(old)
	if old.definition is CardDefinition and not old.face_down:
		gs.left_defs[object_id] = old.definition
	## ("for each permanent put into a graveyard from the battlefield this turn", "if a creature died this turn": tokens too, and what
	## it was as it left, so an animated land counts)
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and dest_zone == EngineEnums.ZoneId.GRAVEYARD:
		gs.died_this_turn += 1
		gs.deaths_this_turn.append({"obj": old, "controller": old.controller_id})
		if bool(last_known.get("creature", old.definition is CardDefinition and (old.definition as CardDefinition).is_creature())):
			gs.creatures_died_this_turn += 1
	## A token, or a copy of a spell anywhere but the stack, ceases to exist (CR 704.5d, 704.5e).
	if (old.is_token and dest_zone != EngineEnums.ZoneId.BATTLEFIELD) or (old.spell_copy and dest_zone != EngineEnums.ZoneId.BATTLEFIELD and dest_zone != EngineEnums.ZoneId.STACK):
		gs.objects.erase(object_id)
		var ceased := gs.log.append(EngineEnums.EventType.ZONE_CHANGE, old.owner_id, {
			from_id = old.object_id,
			to_id = EngineIds.NONE,
			from_zone = old.zone,
			to_zone = dest_zone,
			linked_from = old.object_id,
			definition = old.definition,
			from_controller = old.controller_id,
			was_token = true,
			sacrificed = bool(old.marks.get("sacrificed", false)),
			lki = last_known,
		})
		ceased.object_ids.append(old.object_id)
		if not instead.is_empty() and instead_fn.is_valid():
			instead_fn.call(instead, old, null, last_known)
		return null
	var new_obj := GameObject.new()
	new_obj.object_id = gs.next_object_id
	gs.next_object_id += 1
	new_obj.owner_id = old.owner_id
	if is_shared(dest_zone):
		new_obj.controller_id = old.controller_id if dest_owner < 0 else dest_owner
	else:
		new_obj.controller_id = dest_player
	new_obj.zone = dest_zone
	## ("cards in your graveyard that were put there from the battlefield this turn")
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD:
		new_obj.marks["gy_turn"] = gs.turn_number
		new_obj.marks["gy_from"] = old.zone
	## A transformed double-faced card is its front face again anywhere but the battlefield (CR 712.8).
	new_obj.definition = old.front_def if old.front_def != null else old.definition
	## A modal double-faced card being cast or played as its back face keeps that face up (CR 712.11b, 712.12).
	if old.marks.has("back up") and (dest_zone == EngineEnums.ZoneId.STACK or dest_zone == EngineEnums.ZoneId.BATTLEFIELD):
		new_obj.definition = old.definition
		new_obj.front_def = old.front_def
	## A copy (Clone) is the card it really is everywhere else (CR 707.2 copy effects last only while it's a permanent).
	if old.printed_def != null:
		new_obj.definition = old.printed_def
	new_obj.timestamp = gs.next_timestamp
	gs.next_timestamp += 1
	new_obj.linked_from = old.object_id
	if gs.entering_face_down and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.face_down = true
		gs.entering_face_down = false
	## ("return it to the battlefield. It's an Aura enchantment with enchant creature you control")
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.marks.has("enters_as"):
		new_obj.printed_def = new_obj.definition
		new_obj.definition = old.marks["enters_as"]
	## What an effect did to a permanent spell ("Target spell becomes blue") goes on applying to the permanent it becomes (CR 400.7a).
	if old.zone == EngineEnums.ZoneId.STACK and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		for held in gs.effects:
			if held is ContinuousEffect and (held as ContinuousEffect).object_ids.has(old.object_id):
				(held as ContinuousEffect).object_ids.append(new_obj.object_id)
	new_obj.instance_uuid = old.instance_uuid
	new_obj.face_id = old.face_id
	## (a copy of a permanent spell becomes a token as it resolves, CR 707.10f)
	new_obj.is_token = old.is_token or (old.spell_copy and dest_zone == EngineEnums.ZoneId.BATTLEFIELD)
	new_obj.spell_copy = old.spell_copy and dest_zone == EngineEnums.ZoneId.STACK
	if new_obj.spell_copy and old.marks.has("prepared_by"):
		## Casting the copy unprepares the creature (CR 722.3c).
		new_obj.marks["prepared spell"] = true
		var prep: GameObject = gs.objects.get(int(old.marks["prepared_by"]))
		if prep != null:
			prep.marks.erase("prepared")
			prep.marks.erase("prepared_copy")
	new_obj.is_commander = old.is_commander
	new_obj.printing = old.printing  ## the same physical card (CR 400.7 makes a new object, not a new card)
	new_obj.tapped = dest_zone == EngineEnums.ZoneId.BATTLEFIELD and _etb_tapped(old.definition, new_obj.controller_id)
	new_obj.summoned_this_turn = dest_zone == EngineEnums.ZoneId.BATTLEFIELD
	new_obj.damage_marked = 0
	## ("if it entered from your graveyard or you cast it from your graveyard")
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.marks["entered_from"] = old.cast_from if old.zone == EngineEnums.ZoneId.STACK else old.zone
	## What a spell carries onto the battlefield: kicker, how it was cast, face-down status, dash and suspend haste.
	if old.zone == EngineEnums.ZoneId.STACK and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.kicked = old.kicked
		new_obj.cast_from = old.cast_from
		new_obj.cast_mode = old.cast_mode
		new_obj.face_down = old.face_down
		new_obj.dashed = old.dashed
		new_obj.granted_haste = old.granted_haste
		new_obj.ward_extra = old.ward_extra
		new_obj.gift_promised = old.gift_promised
		new_obj.x_paid = old.x_paid
		new_obj.mana_spent = old.mana_spent
		new_obj.colors_spent = old.colors_spent.duplicate()
		new_obj.bestowed = old.bestowed
		new_obj.chosen_type = old.chosen_type
		new_obj.chosen_color = old.chosen_color
		new_obj.chosen_name = old.chosen_name
		for mk in ["as_chosen", "exile instead of graveyard", "evoked", "blitzed", "warped", "bargained", "evidence collected",
				"offspring paid", "squad", "teamwork", "prototyped", "converted", "disturbed", "cleaved", "mutating", "sneaked",
				"bestowing", "sneak_defender", "evidence", "phyrexian_life", "enter_copy_of", "sac_cleanup", "spent_amounts", "chosen_player_pick",
				"paid_types", "cost", "cost_had", "enter_with", "kick_paid", "paid_mode", "main_phase_cast"]:
			if old.marks.has(mk):
				new_obj.marks[mk] = old.marks[mk]
		## Cards exiled as an additional cost are "the exiled card" / "exiled with it" of the permanent (CR 607.2q: Champion of the
		## Path, Fear of Abduction).
		for xid in old.marks.get("cost_exiled", []):
			var xo: GameObject = gs.objects.get(int(xid))
			if xo != null:
				xo.marks["exiled_with"] = new_obj.object_id
				new_obj.imprinted.append(int(xid))
		if old.front_def != null:
			new_obj.front_def = old.front_def
			new_obj.definition = old.definition
	gs.objects.erase(object_id)
	new_obj.game = weakref(gs)
	gs.objects[new_obj.object_id] = new_obj
	_insert(dst, new_obj.object_id)
	_add_commander_id(new_obj)
	## (what it was on, for "When ~ leaves the battlefield, that creature's controller sacrifices it")
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and old.attached_to != 0:
		new_obj.marks["was_on"] = old.attached_to
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		_on_enter(gs, new_obj)
	## A merged (mutated) permanent's other cards go to the same zone (CR 721.3 / 702.140).
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and not old.merged.is_empty() and dest_zone != EngineEnums.ZoneId.BATTLEFIELD:
		for md in old.merged:
			var part := GameObject.new()
			part.object_id = gs.next_object_id
			gs.next_object_id += 1
			part.owner_id = old.owner_id
			part.controller_id = dest_player if dest_player >= 0 else old.owner_id
			part.zone = dest_zone
			part.definition = md
			part.timestamp = gs.next_timestamp
			gs.next_timestamp += 1
			part.instance_uuid = "o%d" % part.object_id
			part.game = weakref(gs)
			gs.objects[part.object_id] = part
			_insert(dst, part.object_id)
	var ev := gs.log.append(EngineEnums.EventType.ZONE_CHANGE, new_obj.owner_id, {
		from_id = old.object_id,
		to_id = new_obj.object_id,
		from_zone = old.zone,
		to_zone = dest_zone,
		linked_from = old.object_id,
		definition = old.definition,
		from_controller = old.controller_id,
		was_token = old.is_token,
		sacrificed = bool(old.marks.get("sacrificed", false)),
		lki = last_known,
	})
	ev.object_ids.append(old.object_id)
	ev.object_ids.append(new_obj.object_id)
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and old.attached_to != 0:
		gs.log.append(EngineEnums.EventType.UNATTACHED, old.controller_id, {object_id = old.object_id, host = old.attached_to, now_id = new_obj.object_id})
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.zone != EngineEnums.ZoneId.STACK:
		AttachEffects.entered(gs, new_obj)
	## ... and the replacement's controller gets the token it promised.
	if replaced_by != null and not replaced_spec.is_empty():
		var token_def := TokenCatalog.new().from_spec(replaced_spec)
		var made := create(replaced_by.controller_id, EngineEnums.ZoneId.BATTLEFIELD, {definition = token_def, is_token = true, controller_id = replaced_by.controller_id})
		if made != null:
			gs.log.append(EngineEnums.EventType.ZONE_CHANGE, replaced_by.controller_id, {from_id = 0, to_id = made.object_id,
				from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0})
	if not instead.is_empty():
		if str(instead["rule"]["to"]) == "BOTTOM" and dst.object_ids.has(new_obj.object_id):
			dst.object_ids.erase(new_obj.object_id)
			dst.object_ids.append(new_obj.object_id)
		if instead_fn.is_valid():
			instead_fn.call(instead, old, new_obj, last_known)
	if shuffle_in and shuffle_fn.is_valid():
		gs.log.append(EngineEnums.EventType.NOTE, new_obj.owner_id, {"text": "%s is revealed and shuffled into its owner's library." % (new_obj.definition as CardDefinition).name if new_obj.definition is CardDefinition else "?"})
		shuffle_fn.call(new_obj.owner_id)
	return new_obj


## A copy of a card or spell in exile that `pid` may cast (CR 707.12, 722.3): an object that isn't a card (GameObject.spell_copy).
func make_spell_copy(pid: int, def: CardDefinition) -> GameObject:
	var o := create(pid, EngineEnums.ZoneId.EXILE, {definition = def, controller_id = pid})
	if o != null:
		o.spell_copy = true
	return o


## The creature becomes prepared (CR 722.3): its controller gets a copy of its prepare spell in exile, castable while it stays
## prepared. Nothing happens if it already is or has no prepare spell.
func prepare(creature: GameObject) -> bool:
	var gs := _gs()
	if gs == null or creature == null or creature.zone != EngineEnums.ZoneId.BATTLEFIELD or creature.face_down or not (creature.definition is CardDefinition):
		return false
	var spell := (creature.definition as CardDefinition).prepare_spell
	if spell == null or bool(creature.marks.get("prepared", false)):
		return false
	var copy := make_spell_copy(creature.controller_id, spell)
	if copy == null:
		return false
	copy.marks["prepared_by"] = creature.object_id
	creature.marks["prepared"] = true
	creature.marks["prepared_copy"] = copy.object_id
	gs.log.append(EngineEnums.EventType.NOTE, creature.controller_id, {"text": "%s is prepared: %s can be cast from exile." % [(creature.definition as CardDefinition).name, spell.name]})
	return true


## It becomes unprepared: the copy in exile ceases to exist.
func unprepare(creature: GameObject) -> void:
	if creature == null or not bool(creature.marks.get("prepared", false)):
		return
	var copy_id := int(creature.marks.get("prepared_copy", 0))
	creature.marks.erase("prepared")
	creature.marks.erase("prepared_copy")
	if copy_id != 0:
		remove_copy(copy_id)


func remove_copy(object_id: int) -> void:
	var gs := _gs()
	var o: GameObject = gs.objects.get(object_id) if gs != null else null
	if o == null or not o.spell_copy:
		return
	var z := get_zone(o.zone, o.owner_id)
	if z != null:
		z.object_ids.erase(object_id)
	gs.objects.erase(object_id)


## Copies in exile (state-based, CR 704.5e, 722.3c): one stays only while the creature it belongs to is prepared on the battlefield,
## and follows that creature to a new controller. A copy made to be cast right away that wasn't cast is gone.
func check_spell_copies() -> void:
	var gs := _gs()
	if gs == null:
		return
	for p in _player_zones.size():
		var ex := get_zone(EngineEnums.ZoneId.EXILE, p)
		for oid in ex.object_ids.duplicate():
			var o: GameObject = gs.objects.get(oid)
			if o == null or not o.spell_copy:
				continue
			var host: GameObject = gs.objects.get(int(o.marks.get("prepared_by", 0)))
			if host == null or host.zone != EngineEnums.ZoneId.BATTLEFIELD or int(host.marks.get("prepared_copy", 0)) != o.object_id:
				remove_copy(int(oid))
			elif host.controller_id != o.controller_id:
				ex.object_ids.erase(oid)
				o.owner_id = host.controller_id
				o.controller_id = host.controller_id
				_insert(get_zone(EngineEnums.ZoneId.EXILE, host.controller_id), int(oid))


## A permanent whose static ability replaces this creature's death (Kalitas), or null.
func _death_replacer(gs: GameState, dying: GameObject) -> GameObject:
	var bf := get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return null
	for oid in bf.sources():
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.controller_id == dying.controller_id or not (o.definition is CardDefinition):
			continue
		for ab in (o.definition as CardDefinition).abilities:
			if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).speaks(o, "dies_exile_make_token"):
				return o
	return null


## A permanent with "If a <creature matching its query> would die, exile it instead" covers this creature.
func _dies_exiled(gs: GameState, dying: GameObject) -> bool:
	if not (dying.definition is CardDefinition) or not (dying.definition as CardDefinition).is_creature():
		return false
	var bf := get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.phased_out or not (o.definition is CardDefinition):
			continue
		for ab in (o.definition as CardDefinition).abilities:
			if ab is Ability and (ab as Ability).kind == &"STATIC" and not (ab as Ability).unparsed and (ab as Ability).speaks(o, "dies_exile_query") \
					and Query._matches(dying, o, (ab as Ability).static_spec["dies_exile_query"] as Dictionary):
				return true
	return false


func _last_known(old: GameObject) -> Dictionary:
	if old.zone != EngineEnums.ZoneId.BATTLEFIELD or not lki_fn.is_valid():
		return {}
	var out: Variant = lki_fn.call(old)
	if not (out is Dictionary):
		return {}
	(out as Dictionary)["situation"] = Query.situation(old)
	return out


## -1 = automatic, 0 = the player declined the optional reveal/payment, 1 = accepted. Set by the table around a land play.
var etb_choice: int = -1



func _etb_tapped(definition, controller: int) -> bool:
	if not (definition is CardDefinition):
		return false
	var def := definition as CardDefinition
	if def.enters_tapped():
		return true

	var rule := EtbRules.parse(def)
	if rule.is_empty():
		return false
	var gs := _gs()
	if gs == null:
		return false
	var hand: Array = []
	var hz := get_zone(EngineEnums.ZoneId.HAND, controller)
	if hz != null:
		for oid in hz.object_ids:
			hand.append(gs.objects.get(oid))
	var mine: Array = []
	var bz := get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bz != null:
		for oid in bz.object_ids:
			var o: GameObject = gs.objects.get(oid)
			if o != null and o.controller_id == controller:
				mine.append(o)
	var life := int(gs.players[controller].life) if controller >= 0 and controller < gs.players.size() else 0
	var kind := str(rule.get("kind"))
	## The player's own answer ("reveal a card?", "pay life?") when the table asked; otherwise automatic.
	if etb_choice >= 0 and (kind == "REVEAL" or kind == "PAY_LIFE"):
		if etb_choice == 0:
			return true
		if kind == "REVEAL":
			return not EtbRules._any_has(hand, rule.get("types", []))
		if life <= int(rule.get("n", 0)):
			return true
		gs.players[controller].life -= int(rule.get("n", 0))
		gs.log.append(EngineEnums.EventType.LIFE_CHANGE, controller, {to_player = controller, amount = int(rule.get("n", 0))})
		return false
	var live_opponents := 0
	var lowest_life := 1 << 30
	for pl in gs.players:
		if not pl.lost:
			lowest_life = mini(lowest_life, int(pl.life))
		if pl.player_id != controller and not pl.lost:
			live_opponents += 1
	var opp_lands := 0
	if bz != null:
		for oid2 in bz.object_ids:
			var o2: GameObject = gs.objects.get(oid2)
			if o2 != null and o2.controller_id != controller and o2.definition is CardDefinition and (o2.definition as CardDefinition).is_land():
				opp_lands += 1
	var tapped := EtbRules.tapped_on_entry(rule, hand, mine, life, live_opponents, {"lowest_life": lowest_life, "opponent_lands": opp_lands})
	if str(rule.get("kind")) == "PAY_LIFE" and not tapped:
		gs.players[controller].life -= int(rule.get("n", 0))
		gs.log.append(EngineEnums.EventType.LIFE_CHANGE, controller, {to_player = controller, amount = int(rule.get("n", 0))})
	return tapped


func _gs() -> GameState:
	if _state_ref == null:
		return null
	return _state_ref.get_ref() as GameState


func _make(zone_id: int, owner_id: int, ordered: bool) -> Zone:
	var z := Zone.new()
	z.zone_id = zone_id
	z.owner_id = owner_id
	z.ordered = ordered
	return z


func _insert(zone: Zone, object_id: int) -> void:
	# Index 0 is the top of ordered piles (library, graveyard).
	if zone.zone_id == EngineEnums.ZoneId.LIBRARY or zone.zone_id == EngineEnums.ZoneId.GRAVEYARD:
		zone.object_ids.insert(0, object_id)
	else:
		zone.object_ids.append(object_id)


func _detach_from_hosts(retired_id: int) -> void:
	var gs := _gs()
	var bf := get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if gs == null or bf == null:
		return
	for hid in bf.object_ids:
		var host: GameObject = gs.objects.get(hid)
		if host != null:
			host.attachments.erase(retired_id)


func _add_commander_id(obj: GameObject) -> void:
	if not obj.is_commander:
		return
	if obj.zone != EngineEnums.ZoneId.COMMAND and obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var gs := _gs()
	if gs == null or obj.owner_id < 0 or obj.owner_id >= gs.players.size():
		return
	var ids := gs.players[obj.owner_id].commander_ids
	if not ids.has(obj.object_id):
		ids.append(obj.object_id)


func _drop_commander_id(obj: GameObject) -> void:
	if not obj.is_commander:
		return
	var gs := _gs()
	if gs == null or obj.owner_id < 0 or obj.owner_id >= gs.players.size():
		return
	gs.players[obj.owner_id].commander_ids.erase(obj.object_id)


## Per-turn facts the "morbid" / "revolt" family asks about: a creature died this turn, a permanent left under a
## player's control this turn.
func _note_left_battlefield(gs: GameState, old: GameObject, dest_zone: int) -> void:
	if old.controller_id >= 0 and old.controller_id < gs.players.size():
		gs.players[old.controller_id].permanents_left_this_turn += 1



## "~ enters with two +1/+1 counters on it" / "...with a shield counter on it": what it enters with, read from the
## Oracle text (unconditional lines only: "if ..." forms are left to the card).
static func enters_with_counters(def: CardDefinition) -> Array:
	var out: Array = []
	var re := RegEx.create_from_string("(?i)^(?:~|this [a-z]+) enters(?: tapped)? with (a|an|one|two|three|four|five|six|seven|eight|nine|ten|x|\\d+) (-1/-1|\\+1/\\+1|[a-z]+) counters? on (?:it|him|her|them)\\.?$")
	for raw in OracleIr.normalize(def).split("\n"):
		var m := re.search(str(raw).strip_edges())
		if m == null:
			continue
		## A fixed number of "+1/+1" counters is already read as an ability by OracleIr; only "X +1/+1 counters" is done here.
		if m.get_string(2) == "+1/+1" and m.get_string(1).to_lower() != "x":
			continue
		out.append({"name": m.get_string(2).to_lower(), "n": OracleIr._num(m.get_string(1)), "x": m.get_string(1).to_lower() == "x"})
	return out


## Whether this one line is done by enters_with_counters (the reader leaves it alone then, or the counters would come twice).
static func enters_with_line(line: String) -> bool:
	var d := CardDefinition.new()
	d.name = "~"
	d.oracle_text = line
	return not enters_with_counters(d).is_empty()


## "Each other Angel you control enters with an additional +1/+1 counter on it for each Angel you already control" (Giada),
## "Each Dragon you control enters with an additional +1/+1 counter" (Dragonstorm Globe), Metallic Mimic: statics of the
## permanents already on the battlefield that give what enters extra counters.
func _enters_with_extra(gs: GameState, entering: GameObject) -> void:
	## (what an ability said about the spell: "that creature enters with an additional +1/+1 counter on it")
	for w in entering.marks.get("enter_with", []):
		entering.counters[str(w.name)] = int(entering.counters.get(str(w.name), 0)) + _entering_counters(entering, str(w.name), int(w.n))
	entering.marks.erase("enter_with")
	var bf: Zone = get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for sid in (gs.layers.static_sources(gs) if gs.layers != null else bf.sources()):
		var src: GameObject = gs.objects.get(sid)
		## (its own ability about "each creature you control" isn't about itself as it enters, CR 614.12)
		if src == null or src == entering or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "enters_extra") \
					or bool(ab.static_spec.get("from_graveyard", false)) != (src.zone == EngineEnums.ZoneId.GRAVEYARD):
				continue
			if gs.layers != null and (gs.layers.loses_abilities(gs, src) or not gs.layers.condition_met(gs, src, ab.static_spec.get("condition", {}))):
				continue
			var spec: Dictionary = ab.static_spec["enters_extra"]
			var q: Dictionary = spec.get("query", {})
			if not Query._matches(entering, src, q):
				continue
			gs.entering_id = entering.object_id
			var raw: Variant = spec.get("n", 1)
			var n: int = int(amount_fn.call(src, raw)) if raw is Dictionary and amount_fn.is_valid() else (0 if raw is Dictionary else int(raw))
			if spec.has("per"):
				n *= maxi(0, Query.count_objects(gs, src, spec["per"]))
			gs.entering_id = 0
			if n <= 0:
				continue
			var called := str(spec.get("name", "+1/+1"))
			entering.counters[called] = int(entering.counters.get(called, 0)) + _entering_counters(entering, called, n)
