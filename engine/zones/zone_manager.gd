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
## Whether a token can't be exiled by what's resolving now (RulesEngine.kept_token).
var keeps_fn: Callable = Callable()
## RulesEngine.enters_as(obj): the permanent it enters as a copy of whether its controller likes it or not, or null.
var enter_as_fn: Callable = Callable()
## (whether a condition holds for a permanent: RulesEngine.condition_now)
var cond_fn: Callable = Callable()
## RulesEngine.can_untap(obj): "~ can't become untapped."
var untap_fn: Callable = Callable()

const AttachEffects := preload("res://engine/abilities/attach_effects.gd")
const RuleWords := preload("res://engine/cards/rule_words.gd")
const InsteadRules := preload("res://engine/replacement/instead_rules.gd")
const Rooms := preload("res://engine/keywords/rooms.gd")
const Fair := preload("res://engine/keywords/fair.gd")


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
	## "Each token that would be created under an opponent's control this turn is created under your control instead." (Crafty Cutpurse)
	if bool(opts.get("is_token", false)) and zone_id == EngineEnums.ZoneId.BATTLEFIELD and gs.token_thief.size() == 2 \
			and int(gs.token_thief[0]) == gs.turn_number and int(opts.get("controller_id", owner_id)) != int(gs.token_thief[1]):
		owner_id = int(gs.token_thief[1])
		opts["controller_id"] = owner_id
	if bool(opts.get("is_token", false)) and zone_id == EngineEnums.ZoneId.BATTLEFIELD and not bool(opts.get("as_is", false)) and opts.get("definition") is CardDefinition \
			and gs.engine != null and gs.engine.get_ref() is RulesEngine:
		## "you may instead create that many tokens that are copies of equipped creature" (SwiftEffects.swap_tokens asked)
		if gs.token_swap.get(int(opts.get("controller_id", owner_id))) is CardDefinition:
			opts["definition"] = (gs.token_swap[int(opts.get("controller_id", owner_id))] as CardDefinition).copy_def()
		opts["definition"] = (gs.engine.get_ref() as RulesEngine).tokens_become(int(opts.get("controller_id", owner_id)), opts["definition"])
	var zone := get_zone(zone_id, owner_id)
	if zone == null:
		return null
	## "Until end of turn, if a creature would enter and it wasn't cast, exile it instead.": a token ceases to exist in exile
	if zone_id == EngineEnums.ZoneId.BATTLEFIELD and gs.uncast_exiled_turn == gs.turn_number and bool(opts.get("is_token", false)) \
			and opts.get("definition") is CardDefinition and (opts["definition"] as CardDefinition).is_creature():
		return null
	var obj := GameObject.new()
	obj.object_id = gs.next_object_id
	gs.next_object_id += 1
	obj.owner_id = owner_id
	obj.controller_id = int(opts.get("controller_id", owner_id))
	obj.zone = zone_id
	obj.definition = opts.get("definition", null)
	if obj.definition is CardDefinition and (obj.definition as CardDefinition).here_def != null and zone_id == EngineEnums.ZoneId.BATTLEFIELD:
		obj.definition = (obj.definition as CardDefinition).here_def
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
		## (a token that's a copy of an Aura: its controller says what it goes on, CR 303.4f)
		if obj.is_token:
			AttachEffects.entered(gs, obj)
	return obj


## What a permanent has as it enters (CR 614.12-style "enters with"): a planeswalker's loyalty counters
## (CR 306.5b), an impending permanent's time counters (CR 702.176a), and the count of nonland permanents
## that entered under each player's control this turn (celebration).
func _on_enter(gs: GameState, obj: GameObject) -> void:
	obj.entered_turn = gs.turn_number
	if not (obj.definition is CardDefinition):
		return
	Rooms.settle(obj)
	_enter_as_copy(gs, obj)
	Rooms.settle(obj)
	_enter_choose_player(gs, obj)
	gs.entered_this_turn.append({"obj": obj, "controller": obj.controller_id})
	var def := obj.definition as CardDefinition
	## (something on the battlefield may have another name from now on: Query.called)
	if def.abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).static_spec.has("host_name")):
		gs.stickered = true
	## (CR 122.6: entering with counters is putting counters on it, so Doubling Season and the like apply)
	if def.type_line.contains("Planeswalker") and not obj.counters.has("loyalty") and not obj.face_down:
		obj.counters["loyalty"] = _entering_counters(obj, "loyalty", int(def.loyalty) if def.loyalty.is_valid_int() else 0)
	## (CR 310.4b: a battle enters with that many defense counters)
	if def.type_line.contains("Battle") and def.defense.is_valid_int() and not obj.counters.has("defense") and not obj.face_down:
		obj.counters["defense"] = _entering_counters(obj, "defense", int(def.defense))
	if obj.cast_mode == "impending" and def.kw().has("impending"):
		obj.counters["time"] = _entering_counters(obj, "time", int(def.kw().impending.n))
	if not def.is_land() and obj.controller_id >= 0 and obj.controller_id < gs.players.size():
		gs.players[obj.controller_id].nonland_entered_this_turn += 1
	if not obj.is_token and obj.controller_id >= 0 and obj.controller_id < gs.players.size():
		gs.players[obj.controller_id].put_permanent_turn = gs.turn_number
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
	for has_counter in obj.marks.get("riot", []):
		if has_counter:
			obj.counters["+1/+1"] = int(obj.counters.get("+1/+1", 0)) + _entering_counters(obj, "+1/+1", 1)
		else:
			obj.granted_haste = true
	for c in enters_with_counters(def) if not obj.face_down else []:
		var add_n: int = obj.x_paid if bool(c.get("x", false)) else int(c.n)
		if bool(c.get("minus", false)):
			add_n = maxi(0, int(c.n) - obj.x_paid)
			obj.tapped = obj.tapped or obj.x_paid <= int(c.tap_max)
			if add_n == 0:
				continue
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
	## ("If you attacked this turn, you may have ~ enter as a copy of ...")
	if spec.has("cond") and not (cond_fn.is_valid() and bool(cond_fn.call(entering, spec["cond"]))):
		return out
	var ids: Array = []
	if spec.has("zone"):
		## ("... of any creature card in a graveyard", "a creature card in exile with a takeover counter on it")
		for p in gs.players:
			ids.append_array(get_zone(Query._zone_id(str(spec["zone"])), p.player_id).object_ids)
	else:
		ids = get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids
	var most := int(amount_fn.call(entering, spec["max_mv"])) if spec.has("max_mv") and amount_fn.is_valid() else 1 << 30
	for oid in ids:
		var o: GameObject = gs.objects.get(oid)
		if o == null or o.object_id == entering.object_id or o.face_down or not (o.definition is CardDefinition) or (o.definition as CardDefinition).cmc > most:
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
## "As ~ enters, exile X creature cards from your graveyard. If you can't, put ~ into its owner's graveyard instead ..." with a counter for each
## (marks "toll_picks" and "toll_with": what was chosen, AbilityExecutor._ask_yard_toll).
func _pay_from_yard(gs: GameState, obj: GameObject, toll: Dictionary, pool: Array, pid: int) -> bool:
	var n := obj.x_paid if str(toll["n"]) == "X" else int(toll["n"])
	if pool.size() < n:
		gs.log.append(EngineEnums.EventType.NOTE, pid, {text = "%s goes to the graveyard: there weren't %d cards to exile for it." % [(obj.definition as CardDefinition).name, n]})
		return false
	var picks: Array = obj.marks["toll_picks"] if obj.marks.get("toll_picks") is Array else []
	pool.sort_custom(func(a: GameObject, b: GameObject) -> bool: return picks.has(a.object_id) and not picks.has(b.object_id))
	var with: Array = obj.marks.get("toll_with", [])
	var kinds: Array = toll.get("each_with", [])
	for i in n:
		move((pool[i] as GameObject).object_id, EngineEnums.ZoneId.EXILE, pid)
		if not kinds.is_empty():
			(obj.marks.get_or_add("enter_with", []) as Array).append({"name": str(with[i]) if i < with.size() else str(kinds[1 % kinds.size()]), "n": 1})
	return true


func _enter_as_copy(gs: GameState, obj: GameObject) -> void:
	if obj.face_down or obj.printed_def != null:
		return
	var own := obj.definition as CardDefinition
	## "Creatures you control enter as a copy of ~." (Essence of the Wild)
	var forced: GameObject = enter_as_fn.call(obj) if enter_as_fn.is_valid() else null
	if forced != null:
		obj.printed_def = own
		obj.definition = Rooms.copiable(forced.definition as CardDefinition).copy_def()
		obj.marks.erase("enter_copy_of")
		gs.log.append(EngineEnums.EventType.NOTE, obj.controller_id, {"text": "%s enters as a copy of %s." % [own.name, (forced.definition as CardDefinition).name]})
		return
	var spec := enter_copy_spec(own)
	if spec.is_empty():
		return
	var chosen: GameObject = null
	## ("you may exile two creature cards from graveyards": with only one there it's no copy)
	if bool(spec.get("pair", false)) and copy_candidates(gs, obj, spec).size() < 2:
		return
	if obj.marks.has("enter_copy_of"):
		var pick := int(obj.marks["enter_copy_of"])
		obj.marks.erase("enter_copy_of")
		if pick <= 0:
			return
		chosen = gs.objects.get(pick)
		if chosen != null and not copy_candidates(gs, obj, spec).has(chosen):
			chosen = null
	if chosen == null:
		var cands := copy_candidates(gs, obj, spec)
		if cands.is_empty():
			return
		chosen = cands[0]
	## ("except if ~ was embalmed, ...": that token has no mana cost, CR 702.128a)
	if bool(spec.get("embalmed_only", false)) and not (obj.is_token and own.mana_cost == ""):
		spec = {"query": spec["query"], "add_types": [], "add_subtypes": [], "add_keywords": []}
	## (a copy of a copy copies the copied values, CR 707.3)
	var copy := Rooms.copiable(chosen.definition as CardDefinition).copy_def()
	if str(spec.get("name", "")) == "~" or bool(spec.get("keep_colors", false)):
		spec = spec.duplicate(true)
		if str(spec.get("name", "")) == "~":
			spec["name"] = own.name
		if bool(spec.get("keep_colors", false)):
			spec["set_colors"] = own.colors.duplicate()
	apply_copy_exceptions(copy, spec)
	## "except it has ~'s other abilities" (Sakashima of a Thousand Faces)
	if bool(spec.get("own_abilities", false)):
		for ab in own.abilities:
			if ab is Ability and not (ab as Ability).static_spec.has("enter_as_copy"):
				copy.abilities.append(ab)
	obj.printed_def = own
	obj.definition = copy
	if spec.has("then"):
		obj.marks["copy_then"] = [str(spec["then"]), chosen.object_id]
	## "its power and toughness are equal to ~'s power and toughness" (Hulking Metamorph: the prototype's when it was cast as one)
	if bool(spec.get("own_size", false)):
		copy.power = own.power
		copy.toughness = own.toughness
	## "you may exile two creature cards from graveyards. If you do, it enters as a copy of one of those cards with a number of additional
	## +1/+1 counters on it equal to the power of the other card." (MireEffects.copied exiles them)
	if bool(spec.get("pair", false)):
		var others := copy_candidates(gs, obj, spec).filter(func(o: GameObject) -> bool: return o != chosen)
		var size := func(o: GameObject) -> int: return int((gs.layers.snapshot(gs, o) as Dictionary).get("power", 0)) if gs.layers != null else 0
		others.sort_custom(func(a: GameObject, b: GameObject) -> bool: return int(size.call(a)) > int(size.call(b)))
		var other: GameObject = gs.objects.get(int(obj.marks.get("enter_copy_with", 0)))
		if other == null or not others.has(other):
			other = others[0]
		obj.marks.erase("enter_copy_with")
		var extra := maxi(0, int(size.call(other)))
		if extra > 0:
			obj.counters["+1/+1"] = int(obj.counters.get("+1/+1", 0)) + _entering_counters(obj, "+1/+1", extra)
		obj.marks["copy_then"] = ["PAIR", chosen.object_id, other.object_id]
	if bool(spec.get("tapped", false)):
		obj.tapped = true
	## "It enters with additional counters on it equal to the same number and kinds of counters the copied permanent has on it." (Dominion Saboteur)
	for kind in (chosen.counters if bool(spec.get("its_counters", false)) else {}):
		var has := int(chosen.counters[kind])
		if has > 0:
			var own_too := int(copy.loyalty) if str(kind) == "loyalty" and copy.loyalty.is_valid_int() else 0
			obj.counters[kind] = int(obj.counters.get(kind, 0)) + _entering_counters(obj, str(kind), has + own_too)
	## ("become a copy of any creature on the battlefield until end of turn")
	if bool(spec.get("this_turn", false)):
		obj.marks["copy_revert"] = own
	## (until it's turned face down: SpareEffects.turn_down)
	if bool(spec.get("until_down", false)):
		obj.marks["until_down"] = true
	for w in spec.get("enters_with", []):
		var more: Dictionary = w
		if (more.has("type") and not copy.type_line.to_lower().contains(str(more["type"]))) or (bool(more.get("yours", false)) and chosen.controller_id != obj.controller_id):
			continue
		var n1 := int(more["n"])
		## (an additional one: with the loyalty a planeswalker enters with, _on_enter)
		if str(more["name"]) == "loyalty" and copy.loyalty.is_valid_int():
			n1 += int(copy.loyalty)
		obj.counters[str(more["name"])] = int(obj.counters.get(str(more["name"]), 0)) + _entering_counters(obj, str(more["name"]), n1)
	if spec.has("if_creature") and copy.type_line.contains("Creature") and (spec["if_creature"] as Dictionary).has("plus_counters"):
		spec = spec.merged({"plus_counters": spec["if_creature"]["plus_counters"]})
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
	if spec.has("loyalty"):
		copy.loyalty = str(int(spec["loyalty"]))
	if bool(spec.get("legendary", false)) and not main_part.contains("Legendary"):
		main_part = "Legendary " + main_part
	if bool(spec.get("snow", false)) and not main_part.contains("Snow"):
		main_part = "Legendary Snow " + main_part.trim_prefix("Legendary ") if main_part.begins_with("Legendary ") else "Snow " + main_part
	for off in spec.get("drop_keywords", []):
		for had in Array(copy.keywords):
			if str(had).to_lower() == str(off).to_lower():
				copy.keywords.erase(had)
		copy.oracle_text = "\n".join(PackedStringArray(Array(copy.oracle_text.split("\n")).filter(func(l: String) -> bool: return not l.to_lower().begins_with(str(off).to_lower()))))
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
	if spec.has("only_subtypes"):
		sub_part = " ".join(PackedStringArray(spec["only_subtypes"]))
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
	var has_it: bool = spec.has("unless_has") and Array(copy.keywords).any(func(h: Variant) -> bool: return str(h).to_lower().begins_with(str(spec["unless_has"])))
	for k in spec.get("add_keywords", []):
		if has_it and str(k).to_lower() == str(spec["unless_has"]):
			continue
		if not copy.keywords.has(str(k)):
			copy.keywords.append(str(k))
	if spec.has("base_pt"):
		copy.power = str((spec["base_pt"] as Array)[0])
		copy.toughness = str((spec["base_pt"] as Array)[1])
	var rules: Array = spec.get("rules", [])
	if has_it:
		rules = rules.filter(func(l: Variant) -> bool: return not str(l).to_lower().begins_with(str(spec["unless_has"])))
	if not rules.is_empty():
		## The quoted abilities are read like any line of the card.
		var extra := CardDefinition.new()
		extra.name = copy.name
		extra.type_line = copy.type_line
		extra.oracle_text = "\n".join(PackedStringArray(rules)).replace("~", "this permanent")
		copy.oracle_text = (copy.oracle_text + "\n" + extra.oracle_text).strip_edges()
		copy.abilities.append_array(OracleIr.translate_permanent(extra))
	## ("if it's a creature, ... has changeling")
	if spec.has("if_creature") and copy.type_line.contains("Creature"):
		apply_copy_exceptions(copy, spec["if_creature"])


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


## Whether it was sacrificed: a token leaves nothing behind for `sacrifice` to hand back.
func gave_up(object_id: int) -> bool:
	var gs := _gs()
	if gs == null or not gs.objects.has(object_id):
		return false
	sacrifice(object_id)
	return not gs.objects.has(object_id)


## "If ~ would enter, sacrifice two untapped lands instead. If you do, put ~ onto the battlefield. If you don't, put it into its owner's
## graveyard." (Lotus Vale, Mox Diamond): static `enter_toll` {act SACRIFICE or DISCARD, n, query, may}.
static func toll_of(obj: GameObject) -> Dictionary:
	if obj == null or not (obj.definition is CardDefinition) or obj.is_token:
		return {}
	for a in (obj.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).static_spec.has("enter_toll"):
			return (a as Ability).static_spec["enter_toll"]
	return {}


## What `pid` could give for it.
func toll_pool(obj: GameObject, toll: Dictionary, pid: int) -> Array:
	var gs := _gs()
	var out: Array = []
	var from := get_zone(EngineEnums.ZoneId.BATTLEFIELD) if str(toll["act"]) == "SACRIFICE" else get_zone(EngineEnums.ZoneId.GRAVEYARD if str(toll["act"]) == "EXILE_GY" else EngineEnums.ZoneId.HAND, pid)
	for id in (from.object_ids if from != null else []):
		var o: GameObject = gs.objects.get(id)
		if o == null or o == obj or o.phased_out or (from.zone_id == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id != pid):
			continue
		if not Query._matches(o, obj, toll["query"]) or (str(toll["act"]) == "SACRIFICE" and sacrifice_fn.is_valid() and not bool(sacrifice_fn.call(o))):
			continue
		out.append(o)
	return out


## Gives it (marks "toll_picks": the ones the player chose, or false for none; else what costs least). False: the card doesn't enter.
func _pay_toll(gs: GameState, obj: GameObject, toll: Dictionary, pid: int) -> bool:
	var picks: Variant = obj.marks.get("toll_picks", [])
	var pool := toll_pool(obj, toll, pid)
	var name := (obj.definition as CardDefinition).name
	if str(toll["act"]) == "EXILE_GY":
		return _pay_from_yard(gs, obj, toll, pool, pid)
	if picks is bool or pool.size() < int(toll["n"]):
		gs.log.append(EngineEnums.EventType.NOTE, pid, {text = "%s goes to the graveyard: nothing was %s for it." % [name, "sacrificed" if str(toll["act"]) == "SACRIFICE" else "discarded"]})
		return false
	pool.sort_custom(func(a: GameObject, b: GameObject) -> bool:
		var first := (picks as Array).has(a.object_id)
		if first != (picks as Array).has(b.object_id):
			return first
		return RulesEngine.mana_value(a) < RulesEngine.mana_value(b))
	var eng: RulesEngine = gs.engine.get_ref() if gs.engine != null else null
	for o in pool.slice(0, int(toll["n"])):
		if str(toll["act"]) == "SACRIFICE":
			sacrifice((o as GameObject).object_id)
		elif eng != null:
			eng.discard_card(pid, (o as GameObject).object_id)
	return true


## A card on its way to the battlefield that is exiled instead: "If a nontoken creature would enter and it wasn't cast, exile it instead."
## (Containment Priest; until end of turn, Hallowed Moonlight), "If ~ would enter and it wasn't cast or no mana was spent to cast it, ..."
func _not_let_in(gs: GameState, old: GameObject) -> bool:
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD:
		return false
	var def := old.definition as CardDefinition if old.definition is CardDefinition else null
	if old.zone == EngineEnums.ZoneId.STACK:
		return def != null and old.mana_spent <= 0 and def.abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).static_spec.has("unpaid_exiled"))
	if def != null and def.abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).static_spec.has("unpaid_exiled")):
		return true
	if gs.turn_number in [gs.uncast_exiled_turn, gs.uncast_cards_turn] and def != null and def.is_creature() and (not old.is_token or gs.uncast_exiled_turn == gs.turn_number):
		return true
	return not old.is_token and OracleIr.RuleWords.standing(gs, "uncast_exiled").any(func(p: Array) -> bool: return Query._matches(old, p[0], p[1]["uncast_exiled"]))


## "If ~ would be put into a graveyard, you may put it on top of its owner's library instead." (static `or_on_top`, Pulmonic Sliver): whether a
## person has that choice about `old`. A bot never takes it, and a token would be gone either way.
func _may_go_on_top(gs: GameState, old: GameObject, dest_zone: int) -> bool:
	if dest_zone != EngineEnums.ZoneId.GRAVEYARD or old.zone != EngineEnums.ZoneId.BATTLEFIELD or old.is_token or not old.merged.is_empty():
		return false
	var eng: RulesEngine = gs.engine.get_ref() as RulesEngine if gs.engine != null else null
	if eng == null or not eng.interactive_seats.has(old.controller_id):
		return false
	return OracleIr.RuleWords.standing(gs, "or_on_top").any(func(p: Array) -> bool: return Query._matches(old, p[0], (p[1] as Dictionary)["or_on_top"])) \
		and not gs.layers.loses_abilities(gs, old)


## Puts a card on top of its owner's library that went to the graveyard a moment ago, as if it had never been there (a row of GameState.diverted).
func on_top_instead(row: Dictionary) -> void:
	var gs := _gs()
	var o: GameObject = gs.objects.get(int(row["id"]))
	if o == null or o.zone != EngineEnums.ZoneId.GRAVEYARD:
		return
	get_zone(EngineEnums.ZoneId.GRAVEYARD, o.owner_id).object_ids.erase(o.object_id)
	o.zone = EngineEnums.ZoneId.LIBRARY
	_insert(get_zone(EngineEnums.ZoneId.LIBRARY, o.owner_id), o.object_id)
	if row.get("ev") is GameEvent:
		(row["ev"] as GameEvent).payload["to_zone"] = EngineEnums.ZoneId.LIBRARY
	var seat := gs.players[o.owner_id]
	seat.graveyard_cards_turn = maxi(0, seat.graveyard_cards_turn - 1)
	## (a permanent didn't die then)
	if row.get("old") is GameObject:
		gs.died_this_turn = maxi(0, gs.died_this_turn - 1)
		gs.deaths_this_turn = gs.deaths_this_turn.filter(func(d: Dictionary) -> bool: return d["obj"] != row["old"])
		if bool(row.get("creature", false)):
			gs.creatures_died_this_turn = maxi(0, gs.creatures_died_this_turn - 1)
	gs.log.append(EngineEnums.EventType.NOTE, o.owner_id, {"text": "%s goes on top of the library instead." % (o.definition as CardDefinition).name})


## (`dest_owner` is who controls it on the battlefield or the stack; -1 leaves that as it was. Player 0 is a player, not "nobody".)
func move(object_id: int, dest_zone: int, dest_owner: int = -1, skip_replacement: bool = false) -> GameObject:
	var gs := _gs()
	if gs == null or not gs.objects.has(object_id):
		return null
	var old: GameObject = gs.objects[object_id]
	## ("While an opponent is searching their library, they exile each card they find.")
	var found := not gs.found_by.is_empty() and old.zone == EngineEnums.ZoneId.LIBRARY and dest_zone != EngineEnums.ZoneId.LIBRARY and old.owner_id == int(gs.found_by["who"])
	if found:
		dest_zone = EngineEnums.ZoneId.EXILE
		dest_owner = old.owner_id
	if dest_zone == EngineEnums.ZoneId.EXILE and old.zone == EngineEnums.ZoneId.BATTLEFIELD and old.is_token and keeps_fn.is_valid() and bool(keeps_fn.call(old)):
		return null
	## "Creature cards in graveyards and libraries can't enter the battlefield.", "Lands can't enter the battlefield.": it stays where it is
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.zone != EngineEnums.ZoneId.BATTLEFIELD and _kept_out(gs, old):
		return null
	## "Until end of turn, if one or more creatures would enter from exile or after being cast from exile, their owners shuffle them into their
	## libraries instead." (Don't Blink)
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and gs.no_blink_turn == gs.turn_number and old.definition is CardDefinition and (old.definition as CardDefinition).is_creature() \
			and (old.zone == EngineEnums.ZoneId.EXILE or (old.zone == EngineEnums.ZoneId.STACK and old.cast_from == EngineEnums.ZoneId.EXILE)):
		var tucked := move(object_id, EngineEnums.ZoneId.LIBRARY, old.owner_id)
		if shuffle_fn.is_valid():
			shuffle_fn.call(old.owner_id)
		return tucked
	## "If a nontoken creature would enter and it wasn't cast, exile it instead." (Containment Priest)
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and _not_let_in(gs, old):
		if old.zone == EngineEnums.ZoneId.EXILE:
			return null
		dest_zone = EngineEnums.ZoneId.EXILE
		dest_owner = old.owner_id
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.zone != EngineEnums.ZoneId.BATTLEFIELD and not gs.entering_face_down:
		var toll := toll_of(old)
		if not toll.is_empty() and not _pay_toll(gs, old, toll, dest_owner if dest_owner >= 0 else old.controller_id):
			if old.zone == EngineEnums.ZoneId.GRAVEYARD:
				return null
			dest_zone = EngineEnums.ZoneId.GRAVEYARD
			dest_owner = old.owner_id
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
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and dest_zone != EngineEnums.ZoneId.EXILE and (old.unearthed or bool(old.marks.get("exile if it would leave", false)) or int(old.marks.get("exile_if_leaves_turn", -1)) == gs.turn_number):
		dest_zone = EngineEnums.ZoneId.EXILE
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and bool(old.marks.get("exile instead of graveyard", false)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If that spell would be put into a graveyard, exile it instead.": only the spell, not the permanent it becomes
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.STACK and bool(old.marks.get("spell goes to exile", false)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## ("... put it on the bottom of its owner's library instead.")
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone == EngineEnums.ZoneId.STACK and bool(old.marks.get("spell goes to bottom", false)):
		old.marks.erase("spell goes to bottom")
		var eng_b: RulesEngine = gs.engine.get_ref() as RulesEngine if gs.engine != null else null
		if eng_b != null:
			return eng_b.put_library_bottom(object_id, old.owner_id)
	## "If ~ would be put into a graveyard from anywhere, exile it instead." (the back of a disturb card; CR 614.6)
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.definition is CardDefinition and not old.face_down \
			and (old.definition as CardDefinition).oracle_text.contains("would be put into a graveyard from anywhere, exile it instead") \
			and OracleIr.normalize(old.definition as CardDefinition).to_lower().contains("if ~ would be put into a graveyard from anywhere, exile it instead") \
			and not (old.zone == EngineEnums.ZoneId.BATTLEFIELD and gs.layers != null and gs.layers.loses_abilities(gs, old)):
		dest_zone = EngineEnums.ZoneId.EXILE
	## "If ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead." (Darksteel
	## Colossus, Progenitus; CR 614.1a)
	var shuffle_in := false
	if dest_zone == EngineEnums.ZoneId.GRAVEYARD and old.zone != EngineEnums.ZoneId.GRAVEYARD and old.definition is CardDefinition \
			and (old.definition as CardDefinition).oracle_text.contains("shuffle it into its owner's library instead") \
			and not (old.zone == EngineEnums.ZoneId.BATTLEFIELD and (old.face_down or (gs.layers != null and gs.layers.loses_abilities(gs, old)))) \
			and OracleIr.normalize(old.definition as CardDefinition).to_lower().contains("if ~ would be put into a graveyard from anywhere, reveal ~ and shuffle it into its owner's library instead"):
		dest_zone = EngineEnums.ZoneId.LIBRARY
		shuffle_in = true
	if not skip_replacement and gs.replacement != null and gs.replacement.has_method("rewrite"):
		var rewritten: int = gs.replacement.rewrite(gs, old, dest_zone)
		if rewritten < 0:
			return null
		dest_zone = rewritten
	## An Attraction that would go anywhere but exile goes to its owner's junkyard, which is no zone of the game (CR 717.6).
	var junked: bool = old.zone == EngineEnums.ZoneId.BATTLEFIELD and not old.is_token and not dest_zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.BATTLEFIELD] \
		and Fair.is_attraction(old.printed_def if old.printed_def != null else old.definition)
	if junked:
		dest_zone = EngineEnums.ZoneId.COMMAND
	var src := get_zone(old.zone, old.owner_id)
	## A card goes to its owner's hand, library, graveyard and exile, whoever moves it (CR 400.3).
	var dest_player := dest_owner if is_shared(dest_zone) else old.owner_id
	var dst := get_zone(dest_zone, dest_player)
	if src == null or dst == null:
		return null
	if old.zone == dest_zone and src == dst:
		return old
	## An Aura with nothing it could be put on doesn't enter (CR 303.4g).
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.zone != EngineEnums.ZoneId.STACK and not gs.entering_face_down and gs.entering_down.is_empty() \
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
	if (old.is_token and dest_zone != EngineEnums.ZoneId.BATTLEFIELD) or (old.spell_copy and dest_zone != EngineEnums.ZoneId.BATTLEFIELD and dest_zone != EngineEnums.ZoneId.STACK) or junked:
		if junked:
			gs.players[old.owner_id].junkyard.append(old.printed_def if old.printed_def != null else old.definition)
		if gs.stickered:
			Fair.moved(gs, old, null)
		gs.objects.erase(object_id)
		## (it was a new object there for a moment, CR 400.7 and 111.7: "sacrifice a creature. If you do, ..." counts those)
		gs.next_object_id += 1
		var ceased := gs.log.append(EngineEnums.EventType.ZONE_CHANGE, old.owner_id, {
			from_id = old.object_id,
			to_id = EngineIds.NONE,
			from_zone = old.zone,
			to_zone = dest_zone,
			linked_from = old.object_id,
			definition = old.definition,
			from_controller = old.controller_id,
			was_token = not junked,
			sacrificed = bool(old.marks.get("sacrificed", false)),
			by = (gs.acting.back() as StackEntry).controller_id if not gs.acting.is_empty() and gs.acting.back() != null else -1,
			destroyed = gs.destroying,
			lki = last_known,
			old = old,
			group = gs.move_group,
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
		if gs.phase == EngineEnums.Phase.COMBAT and gs.combat is CombatState:
			new_obj.marks["gy_combat"] = (gs.combat as CombatState).get_instance_id()
	## A transformed double-faced card is its front face again anywhere but the battlefield (CR 712.8).
	new_obj.definition = old.front_def if old.front_def != null else old.definition
	## "~ enters under the control of an opponent of your choice." (CR 614.12)
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and new_obj.definition is CardDefinition \
			and (new_obj.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).static_spec.has("enters_under")):
		for step in range(1, gs.players.size()):
			var foe := (new_obj.controller_id + step) % gs.players.size()
			if not gs.players[foe].lost:
				new_obj.controller_id = foe
				break
	## "If a creature would enter the battlefield under an opponent's control this turn, it enters under your control instead." (Gather Specimens)
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and not gs.takers.is_empty():
		new_obj.controller_id = AbilityExecutor.DipperEffects.MerlinEffects.taker_of(gs, new_obj.controller_id,
			gs.entering_face_down or (new_obj.definition is CardDefinition and (new_obj.definition as CardDefinition).is_creature()))
	## A modal double-faced card being cast or played as its back face keeps that face up (CR 712.11b, 712.12).
	if old.marks.has("back up") and (dest_zone == EngineEnums.ZoneId.STACK or dest_zone == EngineEnums.ZoneId.BATTLEFIELD):
		new_obj.definition = old.definition
		new_obj.front_def = old.front_def
	## A copy (Clone) is the card it really is everywhere else (CR 707.2 copy effects last only while it's a permanent).
	if old.printed_def != null:
		new_obj.definition = Rooms.copiable(old.printed_def)
	## A prototyped permanent is the whole card again anywhere else (CR 718.4)
	if new_obj.definition is CardDefinition and (new_obj.definition as CardDefinition).prototype_of != null and not (old.zone == EngineEnums.ZoneId.STACK and dest_zone == EngineEnums.ZoneId.BATTLEFIELD):
		new_obj.definition = (new_obj.definition as CardDefinition).prototype_of
	## (Grist is a creature too anywhere but there)
	if new_obj.definition is CardDefinition and (new_obj.definition as CardDefinition).in_zone(dest_zone == EngineEnums.ZoneId.BATTLEFIELD) != new_obj.definition:
		new_obj.definition = (new_obj.definition as CardDefinition).in_zone(dest_zone == EngineEnums.ZoneId.BATTLEFIELD)
	new_obj.timestamp = gs.next_timestamp
	gs.next_timestamp += 1
	new_obj.linked_from = old.object_id
	## ("Whenever a player plays a card exiled with ~")
	if old.zone == EngineEnums.ZoneId.EXILE and dest_zone in [EngineEnums.ZoneId.STACK, EngineEnums.ZoneId.BATTLEFIELD] and old.marks.has("exiled_with"):
		new_obj.marks["was_exiled_with"] = old.marks["exiled_with"]
	## "Counters remain on ~ as it moves to any zone other than a player's hand or library." (Skullbriar)
	if not old.counters.is_empty() and not dest_zone in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.LIBRARY] and old.definition is CardDefinition \
			and (old.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return a is Ability and bool((a as Ability).static_spec.get("keeps_counters", false))) \
			and not (old.zone == EngineEnums.ZoneId.BATTLEFIELD and gs.layers != null and gs.layers.loses_abilities(gs, old)):
		new_obj.counters = old.counters.duplicate()
	if gs.entering_face_down and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.face_down = true
		gs.entering_face_down = false
	elif not gs.entering_down.is_empty() and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.face_down = true
		new_obj.marks["down_as"] = gs.entering_down
	## ("return it to the battlefield. It's an Aura enchantment with enchant creature you control")
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.marks.has("enters_as"):
		new_obj.printed_def = new_obj.definition
		new_obj.definition = old.marks["enters_as"]
		if bool(old.marks.get("enters_as_eot", false)):
			new_obj.marks["copy_revert"] = new_obj.printed_def
	## What an effect did to a permanent spell ("Target spell becomes blue") goes on applying to the permanent it becomes (CR 400.7a).
	if old.zone == EngineEnums.ZoneId.STACK and dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		for held in gs.effects:
			if held is ContinuousEffect and (held as ContinuousEffect).object_ids.has(old.object_id):
				(held as ContinuousEffect).object_ids.append(new_obj.object_id)
	new_obj.instance_uuid = old.instance_uuid
	new_obj.face_id = old.face_id
	## ("return that card to the battlefield with a +1/+1 counter on it": said about the card it was, from any zone)
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and old.marks.has("enter_with"):
		new_obj.marks["enter_with"] = old.marks["enter_with"]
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
	if old.marks.has("chosen_object") and old.zone == EngineEnums.ZoneId.BATTLEFIELD:
		new_obj.marks["was_chosen_object"] = old.marks["chosen_object"]
	## ("As ~ enters, choose a creature ... it enters attached to that creature": chosen as the spell resolved)
	if old.zone == EngineEnums.ZoneId.STACK and dest_zone == EngineEnums.ZoneId.BATTLEFIELD and bool(old.marks.get("enters_on", false)):
		new_obj.attached_to = old.attached_to
	new_obj.is_commander = old.is_commander
	new_obj.printing = old.printing  ## the same physical card (CR 400.7 makes a new object, not a new card)
	new_obj.tapped = dest_zone == EngineEnums.ZoneId.BATTLEFIELD and _etb_tapped(old.definition, new_obj.controller_id)
	new_obj.summoned_this_turn = dest_zone == EngineEnums.ZoneId.BATTLEFIELD
	new_obj.damage_marked = 0
	## ("if it wasn't put onto the battlefield with this ability")
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD and not gs.acting.is_empty() and gs.acting.back() is StackEntry and (gs.acting.back() as StackEntry).kind != StackEntry.Kind.SPELL:
		new_obj.marks["put_by"] = (gs.acting.back() as StackEntry).source_id
	## ("from among cards exiled with ~ this turn")
	if dest_zone == EngineEnums.ZoneId.EXILE:
		new_obj.marks["ex_turn"] = gs.turn_number
		if not gs.exiled_mvs.is_empty() and int((gs.exiled_mvs[0] as Dictionary)["turn"]) != gs.turn_number:
			gs.exiled_mvs.clear()
		if not new_obj.is_token and new_obj.definition is CardDefinition:
			gs.exiled_mvs.append({"turn": gs.turn_number, "id": new_obj.object_id, "mv": 0 if new_obj.face_down else (new_obj.definition as CardDefinition).cmc})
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
		for mk in ["two_seats", "names", "said", "picked_words", "way", "as_chosen", "chosen_word", "chosen_number", "chosen_object", "exile instead of graveyard", "evoked", "blitzed", "warped", "bargained", "evidence collected",
				"offspring paid", "squad", "teamwork", "prototyped", "converted", "disturbed", "cleaved", "mutating", "sneaked",
				"bestowing", "sneak_defender", "evidence", "phyrexian_life", "enter_copy_of", "sac_cleanup", "spent_amounts", "spent_snow", "spent_from", "chosen_player_pick",
				"rolled_pt", "masked", "riot", "hues", "life_in", "eaten_in", "land_first", "land_second", "paid_types", "discarded_mv", "cost", "cost_had", "enter_with", "kick_paid", "paid_mode", "main_phase_cast", "zone_riders", "shape", "sac_sizes"]:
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
		## (which door of a Room was cast: Rooms.settle)
		if Rooms.is_room(old.front_def):
			new_obj.marks["door_cast"] = 1 if old.definition == (old.front_def as CardDefinition).other_half else 0
	gs.objects.erase(object_id)
	new_obj.game = weakref(gs)
	gs.objects[new_obj.object_id] = new_obj
	_insert(dst, new_obj.object_id)
	_add_commander_id(new_obj)
	if gs.stickered:
		Fair.moved(gs, old, new_obj)
	## (what it was on, for "When ~ leaves the battlefield, that creature's controller sacrifices it")
	if old.zone == EngineEnums.ZoneId.BATTLEFIELD and old.attached_to != 0:
		new_obj.marks["was_on"] = old.attached_to
	if dest_zone == EngineEnums.ZoneId.BATTLEFIELD:
		## ("a permanent entered the battlefield face down under your control this turn")
		if new_obj.face_down and new_obj.controller_id >= 0:
			var came: Dictionary = gs.players[new_obj.controller_id].turn_facts
			came["came_down"] = int(came.get("came_down", 0)) + 1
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
		## whose spell or ability did it (-1: a state-based action, a cost, a turn-based action), and whether by destroying it
		by = (gs.acting.back() as StackEntry).controller_id if not gs.acting.is_empty() and gs.acting.back() != null else -1,
		destroyed = gs.destroying,
		lki = last_known,
		## (as it was, for what it sees leave with it; and what moved together)
		old = old,
		group = gs.move_group,
	})
	ev.object_ids.append(old.object_id)
	ev.object_ids.append(new_obj.object_id)
	if new_obj.zone == EngineEnums.ZoneId.GRAVEYARD and _may_go_on_top(gs, old, dest_zone):
		gs.diverted.append({"id": new_obj.object_id, "pid": old.controller_id, "ev": ev, "old": old, "creature": bool(last_known.get("creature", (old.definition as CardDefinition).is_creature()))})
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
	if found and new_obj.zone == EngineEnums.ZoneId.EXILE:
		RulesEngine.Puppets.found(gs, new_obj)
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
func _kept_out(gs: GameState, card: GameObject) -> bool:
	return OracleIr.RuleWords.standing(gs, "cant_enter").any(func(p: Array) -> bool:
		var rule: Dictionary = p[1]["cant_enter"]
		return (not rule.has("zones") or (rule["zones"] as Array).any(func(z: Variant) -> bool: return Query._zone_id(str(z)) == card.zone)) and Query._matches(card, p[0], rule["query"]))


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
	## (what was attached to it: "attach an Equipment that was attached to ~ to that creature")
	var here := _gs()
	(out as Dictionary)["wore"] = Array(get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids).filter(func(id: int) -> bool:
		return here.objects.get(id) != null and (here.objects[id] as GameObject).attached_to == old.object_id)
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
	if kind == "PAY_LIFE" and controller >= 0 and controller < gs.players.size() and not gs.players[controller].can_pay(int(rule.get("n", 0))):
		return true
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
	var tapped := EtbRules.tapped_on_entry(rule, hand, mine, life, live_opponents, {"lowest_life": lowest_life, "my_turn": gs.active_player_id == controller, "opponent_lands": opp_lands,
		"turns_taken": gs.players[controller].turns_taken})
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
## `only_line`: whether that whole line is one of these.
static func enters_with_counters(def: CardDefinition, only_line: String = "") -> Array:
	var out: Array = []
	## "~ enters with a number of stun counters on it equal to three minus X. If X is 2 or less, it enters tapped." (Slumbering Trudge)
	var less := RegEx.create_from_string("(?i)^~ enters with a number of ([a-z]+) counters on it equal to ([a-z]+) minus x(?:\\. if x is (\\d+) or less, it enters tapped)?\\.?$")
	var re := RegEx.create_from_string("(?i)^(?:~|this [a-z]+) enters(?: tapped)? with (a|an|one|two|three|four|five|six|seven|eight|nine|ten|x|\\d+) (-1/-1|\\+1/\\+1|[a-z]+) counters? on (?:it|him|her|them)\\.?$")
	for raw in ([only_line] if only_line != "" else Array(OracleIr.normalize(def).split("\n"))):
		var fewer := less.search(str(raw).strip_edges())
		if fewer != null:
			out.append({"name": fewer.get_string(1).to_lower(), "n": OracleIr._num(fewer.get_string(2)), "x": true, "minus": true,
				"tap_max": int(fewer.get_string(3)) if fewer.get_string(3) != "" else -1})
			continue
		var m := re.search(str(raw).strip_edges())
		if m == null or (only_line != "" and not str(raw).strip_edges().substr(m.get_end()).trim_prefix(".").strip_edges().is_empty()):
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
			## ("The next time one or more enchantment creatures you control enter this turn": those that enter together, then never again)
			if bool(src.marks.get("watch_once", false)):
				if int(src.marks.get("used_group", gs.move_group)) != gs.move_group:
					continue
				src.marks["used_group"] = gs.move_group
			## "For each kind of counter on ~, each other Dinosaur you control enters with a counter of that kind on it."
			if bool(spec.get("kinds_on_me", false)):
				for kind in src.counters.keys():
					if int(src.counters[kind]) > 0:
						entering.counters[str(kind)] = int(entering.counters.get(str(kind), 0)) + _entering_counters(entering, str(kind), 1)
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
