class_name SbaManager
extends RefCounted

const Holding := preload("res://engine/layers/holding.gd")
const AttachEffects := preload("res://engine/abilities/attach_effects.gd")

func check(engine: RulesEngine) -> bool:
	var st := engine.state
	## State-based actions wait until a spell or ability has finished (CR 704.4): damage, then "that creature gets +0/+3" saves it.
	if st.resolving > 0 or engine.asking():
		return false
	engine.tell_events()
	if st.stickered:
		KeywordRules.Fair.relend(st)
	## (all performed at the same time, CR 704.3)
	st.move_group += 1
	_check_creatures(engine)
	_check_planeswalkers(engine)
	RulesEngine.AttackTargets.check(engine)
	_check_roles(engine)
	st.zones.check_spell_copies()
	engine.tell_events()
	_check_auras(engine)
	Holding.settle(engine)
	_check_sagas(engine)
	KeywordActions.check_dungeons(engine)
	if engine.kw != null:
		AbilityExecutor.DipperEffects.MerlinEffects.OspreyEffects.AvocetEffects.settle(engine)
		engine.kw.update_speed()
		engine.kw.sync_day_night()
	_check_storied(engine)
	_check_blessing(st)
	_check_life(st)
	_check_commander_damage(st)
	_check_legend(engine)
	for p in st.players:
		if p.lost and not p.loss_told:
			p.loss_told = true
			RulesEngine.Events.tell(engine, "EV_LOST", {"player": p.player_id})
			AbilityExecutor.DipperEffects.MerlinEffects.OspreyEffects.AvocetEffects.GannetEffects.lost(engine, p.player_id)
	_check_game_over(st)
	return st.mode == EngineEnums.EngineMode.CHOOSING_SBA or st.ended


## Ascend (CR 702.131): a player with an ascend permanent who controls ten permanents gets the city's blessing for good.
func _check_blessing(st: GameState) -> void:
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for p in st.players:
		if p.citys_blessing:
			continue
		var ascends := false
		for oid in bf.object_ids:
			var o: GameObject = st.objects.get(oid)
			if o != null and o.controller_id == p.player_id and o.definition is CardDefinition and ("\n" + (o.definition as CardDefinition).oracle_text).contains("\nAscend"):
				ascends = true
				break
		if ascends:
			LayerManager.citys_blessing(st, p.player_id)


## Storied (CR 702.195a): with a storied permanent, three or more artifacts, Sagas and/or legendary permanents you
## control give you an enduring story for the rest of the game.
func _check_storied(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for p in st.players:
		if p.enduring_story:
			continue
		var has_storied := false
		var count := 0
		for oid in bf.object_ids:
			var o: GameObject = st.objects.get(oid)
			if o == null or o.controller_id != p.player_id or not (o.definition is CardDefinition):
				continue
			var def := o.definition as CardDefinition
			if def.kw().has("storied"):
				has_storied = true
			var line := st.layers.line_now(st, o) if st.layers != null else def.type_line
			if line.contains("Artifact") or line.contains("Saga") or line.contains("Legendary"):
				count += 1
		if has_storied and count >= 3:
			p.enduring_story = true


## That player loses the game, unless "If you would lose the game, instead exile ~ and your life total becomes 1." (CR 614.1a) says otherwise.
func lose(st: GameState, p: PlayerState) -> void:
	if not p.lost and AbilityExecutor.EdgeEffects.reprieved(st, p):
		return
	for pair in OracleIr.RuleWords.standing(st, "lose_instead"):
		var src: GameObject = pair[0]
		if src.controller_id == p.player_id and not p.lost:
			var engine: RulesEngine = st.engine.get_ref() as RulesEngine if st.engine != null else null
			if pair[1]["lose_instead"] is Dictionary and engine != null:
				_start_over(engine, p, pair[1]["lose_instead"])
				return
			st.zones.move(src.object_id, EngineEnums.ZoneId.EXILE, src.owner_id)
			## ("... and your life total becomes equal to your starting life total")
			var left := 1 if not pair[1]["lose_instead"] is String else (int(st.rules.starting_life) if st.rules != null else 40)
			if p.life != left:
				st.log.append(EngineEnums.EventType.LIFE_CHANGE, p.player_id, {to_player = p.player_id, amount = absi(left - p.life), gain = p.life < left})
			p.life = left
			return
	p.lost = true


func _check_commander_damage(st: GameState) -> void:
	var need := st.rules.commander_damage_to_lose if st.rules else 21
	for p in st.players:
		for k in p.commander_damage_from.keys():
			if int(p.commander_damage_from[k]) >= need and not p.lost and not _cant_lose(st, p):
				lose(st, p)


func apply_choose(engine: RulesEngine, player_id: int, keep_id: int) -> bool:
	var st := engine.state
	if st.mode != EngineEnums.EngineMode.CHOOSING_SBA:
		return false
	if int(st.awaiting.get("player_id", -1)) != player_id:
		return false
	var ids: Array = st.awaiting.get("object_ids", [])
	if not ids.has(keep_id):
		return false
	for oid in ids:
		if int(oid) == keep_id:
			continue
		var obj: GameObject = st.objects.get(int(oid))
		if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			st.zones.move(int(oid), EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	st.mode = EngineEnums.EngineMode.GIVING_PRIORITY
	engine.priority.give(st, st.active_player_id)
	check(engine)
	return true


## CR 704.5f: toughness 0 or less goes to the graveyard (indestructible does not help).
## CR 704.5g / 704.5h: lethal damage, or any damage from a deathtouch source, destroys it
## unless it has indestructible (CR 702.12b).
func _check_creatures(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	var doomed: Array[int] = []
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj == null or not engine.is_creature_now(obj):
			continue
		var toughness := engine.toughness_of(obj)
		if toughness <= 0:
			## A printed "*" toughness reads as 0 until its defining ability is in the engine.
			## Keep those creatures alive instead of killing them on arrival.
			var printed_star: bool = obj.definition is CardDefinition and not (obj.definition as CardDefinition).toughness.is_valid_int()
			if printed_star:
				continue
			doomed.append(obj.object_id)
			continue
		if obj.damage_marked <= 0:
			continue
		var marked := obj.damage_marked
		## "~ can't be destroyed by lethal damage unless lethal damage dealt by a single source is marked on it."
		if RulesEngine.RuleWords.standing(engine.state, "one_blow").any(func(p: Array) -> bool: return p[0] == obj):
			marked = ((obj.marks.get("blows", {}) as Dictionary).values() + [0]).max()
		var lethal := marked >= engine.lethal_size(obj) or obj.deathtouch_damage
		if lethal and not engine.has_keyword(obj, "Indestructible"):
			doomed.append(obj.object_id)
	for oid in doomed:
		var obj: GameObject = st.objects.get(oid)
		if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			## Toughness 0 or less isn't destruction (CR 704.5f); lethal damage is, so regeneration applies (CR 704.5g).
			if engine.toughness_of(obj) <= 0:
				st.zones.move(oid, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
			else:
				engine.destroy_permanent(obj, true)


func _check_life(st: GameState) -> void:
	for p in st.players:
		## "You don't lose the game for having 0 or less life." (Platinum Angel's narrower cousins: Georgiou) covers life only (CR 704.5a).
		if ((p.life <= 0 and not _cant_lose(st, p, "no_lose_life")) or p.poison >= 10) and not p.lost and not _cant_lose(st, p):
			lose(st, p)
		## CR 704.5b: a player who would have drawn from an empty library since the last check
		if p.drew_from_empty:
			p.drew_from_empty = false
			if not p.lost and not _cant_lose(st, p):
				lose(st, p)


func _check_legend(engine: RulesEngine) -> void:
	var st := engine.state
	if st.mode == EngineEnums.EngineMode.CHOOSING_SBA:
		return
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	var by_key := {}
	for oid in bf.object_ids:
		var obj: GameObject = st.objects.get(oid)
		if obj == null or obj.definition == null or not (obj.definition is CardDefinition):
			continue
		var def := obj.definition as CardDefinition
		if not (st.layers.line_now(st, obj) if st.layers != null else def.type_line).contains("Legendary"):
			continue
		if OracleIr.FixedWords.legend_free(st, obj):
			continue
		var key := "%d|%s" % [obj.controller_id, KeywordRules.Fair.name_of(obj) if st.stickered else def.name]
		if not by_key.has(key):
			by_key[key] = []
		by_key[key].append(obj.object_id)
	## (a legendary creature with every nonlegendary creature card's name: Spy Kit)
	for kid in st.all_names:
		var spy: GameObject = st.objects.get(int(kid))
		if spy == null:
			continue
		var alike: Array = []
		for ids in by_key.values():
			for oid2 in ids:
				var other: GameObject = st.objects.get(int(oid2))
				if other.controller_id == spy.controller_id and (other == spy or Query.same_name(other, spy)):
					alike.append(other.object_id)
		if alike.has(spy.object_id) and alike.size() > 1:
			by_key["%d|*%d" % [spy.controller_id, spy.object_id]] = alike
	for key in by_key.keys():
		var group: Array = by_key[key]
		if group.size() < 2:
			continue
		var controller := int(str(key).get_slice("|", 0))
		st.mode = EngineEnums.EngineMode.CHOOSING_SBA
		st.awaiting = {
			player_id = controller,
			type = &"legend",
			object_ids = group,
		}
		return


func _check_game_over(st: GameState) -> void:
	var alive: Array[int] = []
	for p in st.players:
		if not p.lost:
			alive.append(p.player_id)
	if alive.size() <= 1 and st.players.size() > 1:
		st.ended = true
		st.winners = alive
		st.mode = EngineEnums.EngineMode.GAME_OVER
		st.log.append(EngineEnums.EventType.GAME_OVER, 0, {winners = alive})


## CR 704.5i: a planeswalker with no loyalty counters goes to its owner's graveyard.
func _check_planeswalkers(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids.duplicate():
		var obj: GameObject = st.objects.get(oid)
		if obj == null or obj.face_down or not (obj.definition is CardDefinition):
			continue
		if not str(engine.layers.snapshot(st, obj).get("type_line", "")).contains("Planeswalker"):
			continue
		## ("Planeswalkers you control aren't put into their owners' graveyards for having 0 loyalty.")
		if int(obj.counters.get("loyalty", 0)) <= 0 and not RulesEngine.RuleWords.standing(st, "walkers_stay").any(func(w: Array) -> bool:
				return (w[0] as GameObject).controller_id == obj.controller_id):
			st.zones.move(oid, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)


## CR 704.5y: of the Roles one player controls on the same permanent, only the newest stays.
func _check_roles(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	var newest := {}
	var extra: Array = []
	for oid in bf.object_ids:
		var o: GameObject = st.objects.get(oid)
		if o == null or o.attached_to == 0 or not (o.definition is CardDefinition) or not Query._subtype_words((o.definition as CardDefinition).type_line).has("Role"):
			continue
		var key := "%d:%d" % [o.controller_id, o.attached_to]
		if not newest.has(key):
			newest[key] = o
			continue
		var other: GameObject = newest[key]
		var o_newer := o.timestamp > other.timestamp or (o.timestamp == other.timestamp and o.object_id > other.object_id)
		extra.append((other if o_newer else o).object_id)
		if o_newer:
			newest[key] = o
	for xid in extra:
		var gone: GameObject = st.objects.get(xid)
		if gone != null:
			st.zones.move(xid, EngineEnums.ZoneId.GRAVEYARD, gone.owner_id)

## CR 704.5m: an Aura that isn't attached to anything (what it enchanted left) goes to its owner's graveyard.
## It remembers what it was on, for "when enchanted creature dies" (Angelic Destiny).
func _check_auras(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids.duplicate():
		var obj: GameObject = st.objects.get(oid)
		if obj == null or obj.face_down or not (obj.definition is CardDefinition):
			continue
		var host: GameObject = st.objects.get(obj.attached_to) if obj.attached_to != 0 else null
		## Bestow (CR 702.103e): an Aura whose creature left becomes an enchantment creature again and stays.
		if obj.bestowed:
			if host == null or host.zone != EngineEnums.ZoneId.BATTLEFIELD:
				obj.bestowed = false
				obj.attached_to = 0
				obj.summoned_this_turn = false
			continue
		## An Aura that an effect just put here: its controller is about to say what it goes on (AttachEffects.settle). If nobody will, the best.
		if st.homeless.has(oid) and AttachEffects.settle_alone(engine, obj):
			continue
		if not (obj.definition as CardDefinition).type_line.contains("Aura") and not obj.marks.has("as_aura"):
			## Equipment on something it can't be on comes off and stays (CR 704.5n).
			if host != null and host.zone == EngineEnums.ZoneId.BATTLEFIELD and not engine.attachment_ok(obj, host):
				obj.attached_to = 0
			continue
		if host != null and AttachEffects.at_home(obj, host) and engine.attachment_ok(obj, host):
			continue
		## A Curse enchants a player (CR 303.4): legal while that player is in the game.
		var cursed := TargetingManager.decode_player(obj.attached_to)
		if cursed >= 0 and cursed < st.players.size() and not st.players[cursed].lost and not RulesEngine.PlayerWards.protected(engine, cursed, obj):
			continue
		var was_on := obj.attached_to
		var moved: GameObject = st.zones.move(oid, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
		if moved != null:
			moved.aura_host_left = was_on
			_follow_aura(st, int(oid), was_on, moved.object_id)


## CR 400.7f: an Aura's ability that triggered as what it was on left the battlefield finds the card the Aura became ("When enchanted creature
## dies, return ~ to its owner's hand."). Its trigger is on the stack by now; the Aura only fell off after.
func _follow_aura(st: GameState, aura_id: int, host_id: int, card_id: int) -> void:
	if not (st.stack is MagicStack):
		return
	for raw in (st.stack as MagicStack).entries:
		var e: StackEntry = raw
		if e.source_id != aura_id:
			continue
		var was: Variant = e.ctx.get("was")
		if int(e.ctx.get("object_id", 0)) == host_id or (was is GameObject and (was as GameObject).object_id == host_id):
			e.source_id = card_id


## CR 714.4: a Saga whose lore counters reached its final chapter, with no chapter ability of it still on the
## stack, is sacrificed.
func _check_sagas(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids.duplicate():
		var obj: GameObject = st.objects.get(oid)
		if obj == null or obj.face_down or not (obj.definition is CardDefinition):
			continue
		var def := obj.definition as CardDefinition
		if not def.type_line.contains("Saga"):
			continue
		var last := def.saga_final_chapter()
		if last <= 0 or int(obj.counters.get("lore", 0)) < last:
			continue
		var waiting := false
		for e in (st.stack as MagicStack).entries:
			if (e as StackEntry).source_id == obj.object_id:
				waiting = true
				break
		if not waiting:
			## CR 714.4: its controller sacrifices it.
			st.zones.sacrifice(oid)


## "You can't lose the game and your opponents can't win the game." (Herald of Eternal Dawn, Platinum Angel).
func _cant_lose(st: GameState, p: PlayerState, key: String = "cant_lose") -> bool:
	var eng: RulesEngine = st.engine.get_ref() if st.engine != null else null
	if key == "cant_lose" and eng != null and not st.player_wards.is_empty() and RulesEngine.PlayerWards.has(eng, p.player_id, "cant lose"):
		return true
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var o: GameObject = st.objects.get(oid)
		if o == null or o.controller_id != p.player_id or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has(key) and _stands(st, o, ab.static_spec):
				return true
	if st.layers != null and st.layers.handed_statics(st).any(func(h: Array) -> bool: return (h[0] as GameObject).controller_id == p.player_id and (h[1] as Ability).static_spec.has(key)):
		return true
	## "Your opponents can't lose the game." (Abyssal Persecutor)
	return key == "cant_lose" and OracleIr.RuleWords.standing(st, "foes_cant_lose").any(func(q: Array) -> bool: return (q[0] as GameObject).controller_id != p.player_id)


## "As long as ~ is attached to a creature, you don't lose the game for having 0 or less life."
func _stands(st: GameState, o: GameObject, spec: Dictionary) -> bool:
	if not spec.has("condition"):
		return true
	var engine: RulesEngine = st.engine.get_ref() as RulesEngine if st.engine != null else null
	return engine == null or engine.layers == null or engine.layers.condition_met(st, o, spec["condition"])



## "If you would lose the game, instead shuffle your hand, your graveyard, and all permanents you own into your library, then draw seven cards
## and your life total becomes 20." (Lich's Mirror, CR 614.1a)
func _start_over(engine: RulesEngine, p: PlayerState, how: Dictionary) -> void:
	var st := engine.state
	var all: Array = []
	for z in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.GRAVEYARD]:
		all.append_array(st.zones.get_zone(z, p.player_id).object_ids)
	for oid in st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		if st.objects.has(oid) and (st.objects[oid] as GameObject).owner_id == p.player_id:
			all.append(oid)
	st.move_group += 1
	for oid in all:
		if st.objects.has(oid):
			st.zones.move(int(oid), EngineEnums.ZoneId.LIBRARY, p.player_id)
	engine.shuffle_library(p.player_id)
	for _i in int(how["draw"]):
		engine.draw_card(p.player_id)
	var left := int(how["life"])
	if p.life != left:
		st.log.append(EngineEnums.EventType.LIFE_CHANGE, p.player_id, {to_player = p.player_id, amount = absi(left - p.life), gain = p.life < left})
	p.life = left
