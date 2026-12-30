class_name RulesEngine
extends RefCounted

const Bans = preload("res://engine/priority/bans.gd")
const NameEffects = preload("res://engine/abilities/name_effects.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const AttachEffects = preload("res://engine/abilities/attach_effects.gd")
const CombatRules = preload("res://engine/combat/combat_rules.gd")
const Bands = preload("res://engine/combat/bands.gd")
const AttackTargets = preload("res://engine/combat/attack_targets.gd")
const RuleWords = preload("res://engine/cards/rule_words.gd")
const PlayerWards = preload("res://engine/keywords/player_wards.gd")
const DrawRules = preload("res://engine/replacement/draw_rules.gd")
const DiceEffects = preload("res://engine/abilities/dice_effects.gd")
const InsteadRules = preload("res://engine/replacement/instead_rules.gd")
const CostChanges = preload("res://engine/costs/cost_changes.gd")
const LooseMana = preload("res://engine/mana/loose_mana.gd")

## Headless Commander-first rules kernel.

var state: GameState
var mana: ManaManager
var costs: CostManager
var turn: TurnManager
var priority: PriorityManager
var executor: AbilityExecutor
var targeting: TargetingManager
var triggers: TriggerManager
var sba: SbaManager
var layers: LayerManager
## Keyword rules that change casting and activation (kicker, flashback, cycling, ward ...).
var kw: KeywordRules
## The card database the game was built from (meld, "create a token that's a copy of <named card>").
var cards: CardDatabase = null
var _cast_extra: Dictionary = {}
var _cast_life_paid: int = 0
var _cast_plan: Dictionary = {}
var _cast_cover: Dictionary = {}
var _cast_source: int = 0
## How many things were on the stack when the current cast or activation began (see MagicStack.place_at).
var _cast_base: int = 0
## The X named for the ability being activated (-1: none named, the largest that can be paid).
var _act_x_wanted: int = -1
## Who is activating the ability being paid for ("Any player may activate this ability").
var _act_pid: int = -1
## Seats whose player answers choices on screen (targets of effects, discards, hideaway ...). Others are automatic.
var interactive_seats: Array = []
## What interactive_seats and manual_draw_seats are when nobody controls another player (Puppets.settle): {asked, draw}.
var own_seats: Dictionary = {}
## Log position up to which zone changes have been checked for enters-the-battlefield triggers.
var _zone_seq: int = 0
## The events being looked at together right now ("the greatest power among creatures that player controls dies": the others that died with it)
var happened: Array = []
## The one of them that is being told right now, null outside of that
var telling: GameEvent = null
var _payment: ManaCost
var _cast_queries: Array = []
var _cast_targets: Array = []
var _cast_from_command: bool = false
## Seats that click their library to take the draw-step card (CR 504.1). Others draw automatically.
var manual_draw_seats: Array = []
var _act_ability_id: StringName = &""
var _act_paying: bool = false
## (the ability being activated has "waterbend {N}" in its cost, CR 701.67)
var _act_waterbends: bool = false
## The player's picks for the activated ability's choosing costs (GameAction extra "cost_picks", see CostManager.picks).
var _act_cost_picks: Dictionary = {}
## The spell or ability whose cost is being checked or paid: spend-restricted mana ("only to cast a Dinosaur spell")
## is usable only toward it. `_afford_ctx` covers the "could I pay for it?" questions asked before casting.
var _afford_ctx: GameObject = null
var _afford_is_ability: bool = false
## (which ability it is, while its cost is only asked about)
var _afford_ab: Ability = null
var _act_x: int = 0
## How often life had been paid this turn before the ability now being activated (StackEntry ctx life_paid)
var _life_told: int = 0
## Mana sources tapped while paying for the spell or ability in progress (Path of Ancestry's scry).
var _paid_by: Array = []


func _init() -> void:
	state = GameState.new()
	state.engine = weakref(self)
	mana = ManaManager.new()
	costs = CostManager.new()
	turn = TurnManager.new()
	priority = PriorityManager.new()
	executor = AbilityExecutor.new()
	targeting = TargetingManager.new()
	triggers = TriggerManager.new()
	sba = SbaManager.new()
	layers = LayerManager.new()
	state.layers = layers
	kw = KeywordRules.new(self)
	state.replacement = ReplacementManager.new()
	turn.bind(self)


func setup(rules: FormatRules, seed: int = 1) -> void:
	if rules == null:
		rules = FormatRules.commander_4p()
	state = GameState.new()
	state.engine = weakref(self)
	state.rules = rules
	state.rng_seed = seed
	state.rng = RngStream.new()
	state.rng.setup(seed)
	state.log = GameLog.new()
	state.players.clear()
	for i in rules.player_count:
		var p := PlayerState.new()
		p.player_id = i
		p.name = "Player %d" % (i + 1)
		p.life = rules.starting_life
		p.commander_ids = []
		p.mana = ManaPool.new()
		p.game = weakref(state)
		state.players.append(p)
		state.land_played[i] = false
	state.zones = ZoneManager.new()
	state.zones.bind(state)
	state.zones.setup(rules.player_count)
	state.zones.lki_fn = Callable(self, "_lki")
	state.zones.instead_fn = Callable(self, "_after_instead")
	state.zones.counter_fn = Callable(self, "counters_to_put")
	state.zones.amount_fn = Callable(self, "amount_now")
	state.zones.sacrifice_fn = Callable(self, "can_be_sacrificed")
	state.zones.keeps_fn = Callable(self, "kept_token")
	state.zones.untap_fn = Callable(self, "can_untap")
	state.zones.cond_fn = Callable(self, "condition_now")
	state.zones.enter_as_fn = Callable(self, "enters_as")
	state.zones.shuffle_fn = Callable(self, "shuffle_library")
	state.stack = MagicStack.new()
	mana = ManaManager.new()
	mana.bind(state)
	costs = CostManager.new()
	costs.bind(state)
	turn = TurnManager.new()
	turn.bind(self)
	priority = PriorityManager.new()
	executor = AbilityExecutor.new()
	targeting = TargetingManager.new()
	triggers = TriggerManager.new()
	sba = SbaManager.new()
	layers = LayerManager.new()
	state.layers = layers
	kw = KeywordRules.new(self)
	state.replacement = ReplacementManager.new()
	state.combat = CombatState.new()
	_cast_source = 0
	_payment = null
	_cast_queries = []
	_cast_targets = []
	_act_ability_id = &""
	_act_paying = false
	state.active_player_id = 0
	state.priority_player_id = 0
	state.mode = EngineEnums.EngineMode.GIVING_PRIORITY
	state.awaiting = {player_id = 0, type = &"priority"}
	state.phase = EngineEnums.Phase.MAIN_1
	state.step = EngineEnums.Step.PRECOMBAT_MAIN
	state.ended = false
	state.winners.clear()
	state.log.append(EngineEnums.EventType.GAME_START, 0, {
		player_count = rules.player_count,
		seed = seed,
		starting_life = rules.starting_life,
	})
	_zone_seq = state.log.seq()


func setup_demo(demo: DemoSetup, rules: FormatRules = null, seed: int = 1) -> void:
	if rules == null:
		rules = FormatRules.commander_1v1_table()
	setup(rules, seed)
	if demo != null:
		cards = demo.db
		demo.apply(self)
		AbilityExecutor.DipperEffects.paint_commanders(self)


## Told who goes first when a card restarts the game (GameSession: new opening hands). Without one, everybody just draws seven.
var restart_fn: Callable = Callable()


## The card being cast or played as its back face right now (its object id), 0 for none.
var _turned_id := 0


## Turns a modal double-faced card to its back face while it is being looked at, cast or played as that face (CR 712.11b): everything
## about the cast then goes by the back. False when it isn't one, or is turned already. `show_front` turns it back.
func show_back(obj: GameObject) -> bool:
	if obj == null or obj.front_def != null or obj.face_down or not (obj.definition is CardDefinition) or obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]:
		return false
	var d := obj.definition as CardDefinition
	if not d.modal_dfc or d.back_face == null:
		return false
	obj.front_def = d
	obj.definition = d.back_face
	obj.marks["back up"] = true
	return true


## A card with two halves is cast as one of them: the other half (an adventure or omen, the right half of a split card, aftermath), or
## the left half of a split card alone (CR 709.3, 715.3). Turned like a back face, so everything about the cast goes by that half. False
## when there's nothing to turn.
func show_half(obj: GameObject, mode: String) -> bool:
	if obj == null or obj.front_def != null or obj.face_down or not (obj.definition is CardDefinition) or obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.STACK]:
		return false
	var d := obj.definition as CardDefinition
	var other := mode in KeywordRules.HALF_MODES
	if d.other_half == null or mode == "fuse" or (not other and not d.is_split):
		return false
	obj.front_def = d
	obj.definition = d.other_half if other else d.first_half()
	obj.marks["back up"] = true
	return true


## The face or half a cast with this `extra` goes by.
func show_as(obj: GameObject, extra: Dictionary) -> bool:
	return show_back(obj) if str(extra.get("face", "")) == "back" else show_half(obj, str(extra.get("mode", "")))


func show_front(obj: GameObject) -> void:
	if obj != null and obj.marks.has("back up") and obj.front_def != null:
		obj.definition = obj.front_def
		obj.front_def = null
		obj.marks.erase("back up")


## Casting a modal double-faced card as its back face, or playing its back face as a land, from wherever its front could be.
func _legal_back_faces(player_id: int) -> Array:
	var out: Array = []
	for zone_id in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.COMMAND, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.LIBRARY, EngineEnums.ZoneId.GRAVEYARD]:
		var z: Zone = state.zones.get_zone(zone_id, player_id)
		if z == null or (z.object_ids.is_empty() and zone_id != EngineEnums.ZoneId.EXILE):
			continue
		var there: Array = [z.object_ids[0]] if zone_id == EngineEnums.ZoneId.LIBRARY else z.object_ids
		if zone_id == EngineEnums.ZoneId.EXILE:
			there = PlayEffects.in_reach(self, player_id)
		for oid in there:
			var obj: GameObject = state.objects.get(oid)
			if not show_back(obj):
				continue
			var acts: Array = []
			if _is_land(obj):
				if _can_play_land(player_id) and (zone_id == EngineEnums.ZoneId.HAND or can_play_from_exile(player_id, obj) or can_play_from_top(player_id, obj) or can_play_from_graveyard(player_id, obj)):
					acts.append(_card_action(GameAction.Kind.PLAY_LAND, player_id, obj))
			elif zone_id == EngineEnums.ZoneId.GRAVEYARD:
				_offer_graveyard_casts(player_id, obj, acts)
			else:
				_offer_cast(player_id, obj, acts)
			for a in acts:
				(a as GameAction).extra["face"] = "back"
			show_front(obj)
			out.append_array(acts)
	return out


func _card_action(kind: int, player_id: int, obj: GameObject, extra: Dictionary = {}) -> GameAction:
	var a := GameAction.new()
	a.kind = kind
	a.player_id = player_id
	a.object_id = obj.object_id
	a.extra = extra.duplicate()
	return a


func legal_actions(player_id: int) -> Array:
	var out: Array = []
	if state == null or player_id < 0 or player_id >= state.players.size():
		return out
	if state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		return _legal_paying(player_id)
	if state.mode == EngineEnums.EngineMode.CASTING:
		return _legal_choose_targets(player_id)
	if state.mode == EngineEnums.EngineMode.CHOOSING_SBA:
		return _legal_choose_sba(player_id)
	if state.mode == EngineEnums.EngineMode.CHOOSING_REPLACEMENT:
		return _legal_choose_replacement(player_id)
	if state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
		return _legal_decision(player_id)
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		return out
	if int(state.awaiting.get("player_id", -1)) != player_id:
		return out
	var pass_act := GameAction.new()
	pass_act.kind = GameAction.Kind.PASS_PRIORITY
	pass_act.player_id = player_id
	out.append(pass_act)
	if _can_play_land(player_id):
		var hand: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
		if hand != null:
			for oid in hand.object_ids:
				var obj: GameObject = state.objects.get(oid)
				if obj != null and _is_land(obj):
					var a := GameAction.new()
					a.kind = GameAction.Kind.PLAY_LAND
					a.player_id = player_id
					a.object_id = int(oid)
					out.append(a)
		## A land exiled with "you may play it this turn" can be played from exile too, whoever owns it.
		for xid in PlayEffects.in_reach(self, player_id):
			var xo: GameObject = state.objects.get(xid)
			if xo != null and can_play_from_exile(player_id, xo) and _is_land(xo):
				out.append(_card_action(GameAction.Kind.PLAY_LAND, player_id, xo))
		for yid in PlayEffects.in_reach(self, player_id, EngineEnums.ZoneId.GRAVEYARD):
			var yo: GameObject = state.objects.get(yid)
			if yo != null and _is_land(yo) and (not PlayEffects.allowed(self, player_id, yo).is_empty() or (yo.owner_id != player_id and can_play_from_graveyard(player_id, yo))):
				out.append(_card_action(GameAction.Kind.PLAY_LAND, player_id, yo))
		for wid in _their_hand(player_id):
			if _is_land(state.objects[wid]):
				out.append(_card_action(GameAction.Kind.PLAY_LAND, player_id, state.objects[wid]))
		## "You may play lands from the top of your library." (Courser of Kruphix)
		var tlib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
		if tlib != null and not tlib.object_ids.is_empty():
			var tlo: GameObject = state.objects.get(int(tlib.object_ids[0]))
			if tlo != null and _is_land(tlo) and can_play_from_top(player_id, tlo):
				var tla := GameAction.new()
				tla.kind = GameAction.Kind.PLAY_LAND
				tla.player_id = player_id
				tla.object_id = tlo.object_id
				out.append(tla)
		## "You may play lands from your graveyard." (Crucible of Worlds)
		if not play_from_top_permissions(player_id, "play_from_graveyard").is_empty() or KeywordRules.OwnCasts.ZoneCasts.any_for(self, player_id, EngineEnums.ZoneId.GRAVEYARD):
			var glz: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, player_id)
			for glid in (glz.object_ids if glz != null else []):
				var glo: GameObject = state.objects.get(glid)
				if glo != null and _is_land(glo) and can_play_from_graveyard(player_id, glo):
					var gla := GameAction.new()
					gla.kind = GameAction.Kind.PLAY_LAND
					gla.player_id = player_id
					gla.object_id = glo.object_id
					out.append(gla)
	## (graveyard casts, including "you may cast creature spells from your graveyard", come from the cast options below)
	for zone_id in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.COMMAND, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.LIBRARY]:
		var z: Zone = state.zones.get_zone(zone_id, player_id)
		if z == null:
			continue
		## (the library: only its top card, and only with a "cast ... from the top of your library" permission)
		var zids: Array = z.object_ids
		if zone_id == EngineEnums.ZoneId.LIBRARY:
			zids = [] if z.object_ids.is_empty() else [z.object_ids[0]]
		elif zone_id == EngineEnums.ZoneId.EXILE:
			zids = PlayEffects.in_reach(self, player_id)
		for oid in zids:
			var obj: GameObject = state.objects.get(oid)
			if obj != null and not _is_land(obj):
				_offer_cast(player_id, obj, out)
	## Flashback, escape and retrace: casting from the graveyard (another player's, with "you may cast target ... card this turn").
	for goid in PlayEffects.in_reach(self, player_id, EngineEnums.ZoneId.GRAVEYARD):
		var gobj: GameObject = state.objects.get(goid)
		if gobj != null and not _is_land(gobj):
			_offer_graveyard_casts(player_id, gobj, out)
	for hid in _their_hand(player_id):
		if not _is_land(state.objects[hid]):
			_offer_graveyard_casts(player_id, state.objects[hid], out)
	out.append_array(_legal_back_faces(player_id))
	out = out.filter(func(la) -> bool: return (la as GameAction).kind != GameAction.Kind.PLAY_LAND or not Bans.forbids_land(self, player_id, state.objects.get((la as GameAction).object_id)))
	out.append_array(_legal_mana_abilities(player_id, true))
	out.append_array(_legal_activated(player_id))
	out.append_array(kw.special_actions(player_id))
	if state.step == EngineEnums.Step.DECLARE_ATTACKERS and player_id == state.active_player_id:
		var dec := GameAction.new()
		dec.kind = GameAction.Kind.DECLARE_ATTACKERS
		dec.player_id = player_id
		dec.extra = {attackers = _legal_attacker_ids(player_id)}
		out.append(dec)
	return out


## Adds the casts of one card from hand, command zone, exile or the top of the library that are legal now (timing, permissions, targets).
func _offer_cast(player_id: int, obj: GameObject, out: Array) -> void:
	## (a card another player owns, exiled with "you may play it": "you" on it is the player who casts it)
	var was := obj.controller_id
	obj.controller_id = player_id
	_offer_cast_as(player_id, obj, out)
	obj.controller_id = was


func _offer_cast_as(player_id: int, obj: GameObject, out: Array) -> void:
	var whole := obj.definition as CardDefinition if obj.definition is CardDefinition else null
	if whole == null or whole.other_half == null or obj.front_def != null:
		_offer_face(player_id, obj, out)
		return
	## (each half is a spell of its own: what can't be done with one may be fine with the other)
	var turned := show_half(obj, "")
	_offer_face(player_id, obj, out)
	if turned:
		show_front(obj)
	for way in kw.half_options(player_id, obj):
		var mode := str(((way as Dictionary)["extra"] as Dictionary).get("mode", ""))
		if show_half(obj, mode):
			if not _cast_forbidden(obj) and kw.timing_ok(player_id, obj, mode) and not _missing_required_target(obj):
				out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, {"mode": mode}))
			show_front(obj)
			break


func _offer_face(player_id: int, obj: GameObject, out: Array) -> void:
	if _cast_forbidden(obj):
		return
	if obj.zone == EngineEnums.ZoneId.LIBRARY and not can_play_from_top(player_id, obj):
		_offer_graveyard_casts(player_id, obj, out)
		return
	if obj.zone == EngineEnums.ZoneId.EXILE and not can_play_from_exile(player_id, obj):
		## Foretold, plotted, warped and airbent cards are cast from exile in their own mode.
		if obj.exile_cast != "" and obj.owner_id == player_id:
			for xo in kw.face_options(player_id, obj):
				if kw.timing_ok(player_id, obj, str((xo.extra as Dictionary).get("mode", ""))):
					out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, xo.extra))
		## ("you may cast creature spells from among cards you own exiled with ~ by ...")
		elif not _missing_required_target(obj):
			for way in KeywordRules.OwnCasts.ZoneCasts.open_for(self, player_id, obj):
				var from_here := {"mode": "own_cast", "own_idx": str((way as Dictionary)["key"])}
				if kw.timing_ok(player_id, obj, "own_cast", from_here):
					out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, from_here))
		return
	if not kw.timing_ok(player_id, obj, "") or KeywordRules.unpriced(obj.definition as CardDefinition if obj.definition is CardDefinition else null):
		## Offering and sneak have their own timing. (A card with no mana cost is only cast some other way.)
		for so in kw.face_options(player_id, obj):
			var sm := str((so.extra as Dictionary).get("mode", ""))
			if sm != "" and kw.timing_ok(player_id, obj, sm, so.extra):
				out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, so.extra))
		return
	## CR 601.2c: a spell that needs a target can't be cast when there is nothing legal to target.
	if not _missing_required_target(obj):
		out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj))
		for way in KeywordRules.OwnCasts.ZoneCasts.open_for(self, player_id, obj):
			out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, {"mode": "own_cast", "own_idx": str((way as Dictionary)["key"])}))


## The cards in another player's hand this one may play now ("You may play lands and cast spells from that player's hand this turn.").
func _their_hand(player_id: int) -> Array:
	var out := tops_lent(player_id).filter(func(id: int) -> bool: return not KeywordRules.OwnCasts.ZoneCasts.open_for(self, player_id, state.objects[id]).is_empty())
	if state.players[player_id].zone_plays.any(func(z: Dictionary) -> bool: return z.has("hand_of")):
		out.append_array(PlayEffects.in_reach(self, player_id, EngineEnums.ZoneId.HAND).filter(func(id: int) -> bool: return (state.objects[id] as GameObject).owner_id != player_id))
	return out


## The top cards of other libraries this player may look at and play this turn ("you may play the top card of their library": Xanathar).
func tops_lent(player_id: int) -> Array:
	var out: Array = []
	for z in state.players[player_id].zone_plays:
		if (z as Dictionary).has("top_of") and int((z as Dictionary).get("turn", -1)) == state.turn_number:
			var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, int(z["top_of"]))
			if lib != null and not lib.object_ids.is_empty() and not out.has(int(lib.object_ids[0])):
				out.append(int(lib.object_ids[0]))
	return out


func _offer_graveyard_casts(player_id: int, obj: GameObject, out: Array) -> void:
	var was := obj.controller_id
	obj.controller_id = player_id
	for opt in kw.face_options(player_id, obj):
		var how := str((opt.extra as Dictionary).get("mode", ""))
		var turned := show_half(obj, how)
		var fine := kw.timing_ok(player_id, obj, how if how == "own_cast" else "", opt.extra)
		## (what it would do to its targets some other way is judged as it's cast)
		if fine and not (how in ["overload", "own_cast", "disturb"]):
			fine = not _missing_required_target(obj)
		if turned:
			show_front(obj)
		if fine:
			out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, opt.extra))
	obj.controller_id = was


## True when the card's spell ability has a required target slot (not "up to") with no legal choice right now, so a plain cast
## of it would stop at choosing targets (CR 601.2c). Modal spells (targets inside their modes) are not judged here.
func _missing_required_target(obj: GameObject) -> bool:
	if obj == null or not (obj.definition is CardDefinition) or targeting == null:
		return false
	var sp: Ability = (obj.definition as CardDefinition).spell_ability()
	if sp == null or sp.targets.is_empty():
		return false
	for slot in sp.targets:
		## (X can be 0)
		if not (slot is Dictionary) or bool((slot as Dictionary).get("optional", false)) or TargetingManager.TargetGroups.needs_all(slot) or (slot as Dictionary).has("only_if"):
			continue
		## (something chosen as the spell resolves isn't a target)
		if (slot as Dictionary).has("chosen"):
			continue
		if targeting.legal_ids(self, slot, obj.object_id).is_empty():
			return true
	return false


func submit(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	r.mode = state.mode if state else 0
	r.awaiting = state.awaiting if state else {}
	if action == null:
		r.error = "null action"
		return r
	var start: int = state.log.seq() if state and state.log else 0
	## "As its back face": the card is turned while it is being cast or played that way.
	if action.kind in [GameAction.Kind.CAST_SPELL, GameAction.Kind.PLAY_LAND] and str(action.extra.get("face", "")) == "back":
		var turned: GameObject = state.objects.get(action.object_id)
		if not show_back(turned):
			r.error = "no other face to play"
			return r
		_turned_id = turned.object_id
	elif action.kind == GameAction.Kind.CAST_SPELL and state.mode == EngineEnums.EngineMode.GIVING_PRIORITY \
			and show_half(state.objects.get(action.object_id), str(action.extra.get("mode", ""))):
		_turned_id = action.object_id
	match action.kind:
		GameAction.Kind.PLAY_LAND:
			r = _submit_play_land(action)
			if r.ok:
				priority.note_action(state, action.player_id)
		GameAction.Kind.ACTIVATE_MANA_ABILITY:
			r = _submit_activate_mana(action)
			if r.ok:
				priority.note_action(state, action.player_id)
		GameAction.Kind.PASS_PRIORITY:
			r = _submit_pass(action)
		GameAction.Kind.CAST_SPELL:
			r = _submit_cast_spell(action)
		GameAction.Kind.PAY_MANA:
			r = _submit_pay_mana(action)
		GameAction.Kind.CONFIRM_PAY:
			r = _submit_confirm_pay(action)
		GameAction.Kind.CANCEL_CAST:
			r = _submit_cancel_cast(action)
		GameAction.Kind.ACTIVATE_ABILITY:
			r = _submit_activate_ability(action)
			if r.ok and state.mode == EngineEnums.EngineMode.GIVING_PRIORITY:
				priority.note_action(state, action.player_id)
		GameAction.Kind.SUBMIT_DECISION:
			r = _submit_decision(action, true)
		GameAction.Kind.DECLINE_DECISION:
			r = _submit_decision(action, false)
		GameAction.Kind.SPECIAL:
			r = kw.submit_special(action)
			if r.ok:
				priority.note_action(state, action.player_id)
		GameAction.Kind.CHOOSE_TARGETS:
			r = _submit_choose_targets(action)
		GameAction.Kind.CHOOSE_SBA:
			r = _submit_choose_sba(action)
		GameAction.Kind.CHOOSE_REPLACEMENT:
			r = _submit_choose_replacement(action)
		GameAction.Kind.DECLARE_ATTACKERS:
			r = _submit_declare_attackers(action)
			if r.ok:
				priority.note_action(state, action.player_id)
		GameAction.Kind.DECLARE_BLOCKERS:
			r = _submit_declare_blockers(action)
			if r.ok:
				priority.note_action(state, action.player_id)
		_:
			r.error = "not implemented"
	## Called off, or refused: the card in its zone shows its front again.
	if _turned_id != 0 and state.mode != EngineEnums.EngineMode.CASTING and state.mode != EngineEnums.EngineMode.PAYING_COSTS:
		show_front(state.objects.get(_turned_id))
		_turned_id = 0
	process_zone_events()
	r.mode = state.mode if state else 0
	r.awaiting = state.awaiting if state else {}
	if r.ok and state and state.log:
		r.events = state.log.since(start)
	return r


func view() -> GameView:
	var v := GameView.new()
	if state == null:
		return v
	v.player_count = state.players.size()
	v.turn_number = state.turn_number
	v.mode = state.mode
	return v


func is_over() -> bool:
	return state != null and state.ended


func library_size(player_id: int) -> int:
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	return 0 if lib == null else lib.size()


## The most cards a player keeps at the end of their turn: 7, or no limit with "You have no maximum hand size" on a permanent they control.
func max_hand_size(player_id: int) -> int:
	var base := state.rules.max_hand_size if state.rules != null else 7
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return base
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or o.face_down or o.phased_out:
			continue
		## (a line with a condition - a Class's level, "as long as ..." - is a static, below)
		if (o.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return (a as Ability) != null and (a as Ability).static_spec.has("hand_size")):
			continue
		## (a line of its own: in quotes it's another permanent's ability, and "Whenever ~ deals combat damage ... You have no maximum hand size
		## for the rest of the game." only does it then)
		var otext := "\n" + (o.definition as CardDefinition).oracle_text.to_lower()
		## "Players have no maximum hand size." (Price of Knowledge, Spellbook-style for everyone) from any permanent.
		if otext.contains("\nplayers have no maximum hand size") or otext.contains("\neach player has no maximum hand size"):
			return 1000000
		if o.controller_id == player_id and otext.contains("\nyou have no maximum hand size"):
			return 1000000
	## "Your maximum hand size is five / is reduced by two." (statics and emblems), then what lasts for the rest of the game.
	var sets := base
	var adds := 0
	for sid in bf.sources():
		var so: GameObject = state.objects.get(sid)
		if so == null or so.face_down or so.phased_out or not (so.definition is CardDefinition):
			continue
		for a in (so.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(so, "hand_size"):
				continue
			var hs: Dictionary = ab.static_spec["hand_size"]
			if (str(hs.who) == "YOU" and so.controller_id != player_id) or (str(hs.who) == "OPPONENT" and so.controller_id == player_id) \
					or (str(hs.who) == "CHOSEN" and so.chosen_player != player_id) \
					or not layers.condition_met(state, so, ab.static_spec.get("condition", {})):
				continue
			if hs.has("none"):
				return 1000000
			if hs.has("set"):
				sets = amount_now(so, hs["set"])
			adds += int(hs.get("add", 0))
	for pair in layers.handed_statics(state):
		var given := (pair[1] as Ability).static_spec
		if given.has("hand_size") and (pair[1] as Ability).speaks(pair[0], "hand_size") and (given["hand_size"] as Dictionary).has("none") \
				and (str(given["hand_size"]["who"]) == "ANY" or (str(given["hand_size"]["who"]) == "YOU") == ((pair[0] as GameObject).controller_id == player_id)):
			return 1000000
	for hl in state.hand_limits:
		if int(hl.pid) != player_id or (str(hl.until) == "NEXT_TURN" and state.players[int(hl.by)].turns_taken > int(hl.turns)):
			continue
		if hl.has("none"):
			return 1000000
		sets = int(hl.get("set", sets))
		adds += int(hl.get("add", 0))
	return maxi(0, sets + adds)


func hand_size(player_id: int) -> int:
	var hand: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
	return 0 if hand == null else hand.size()


## A player searched a library (their own unless it says whose), for "Whenever an opponent searches their library".
func searched(player_id: int, owner: int = -1) -> void:
	if executor != null and executor.SearchEffects.cant(self, player_id):
		return
	if owner < 0 or owner == player_id:
		note_fact(player_id, "searched")
	Events.tell(self, "EV_SEARCH", {"player": player_id, "at": owner if owner >= 0 else player_id})


func shuffle_library(player_id: int) -> void:
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib != null and lib.object_ids.size() > 1:
		state.rng.shuffle(lib.object_ids)
	Events.tell(self, "EV_SHUFFLE", {"player": player_id, "is": {"caused": not state.acting.is_empty(), "own": Events.acting(self) == player_id}})


const Puppets := preload("res://engine/turn/puppets.gd")


## The player who makes this player's choices: themselves, or whoever controls them (CR 723.5).
func driver_of(pid: int) -> int:
	return pid if state.puppets.is_empty() else Puppets.driver_of(self, pid)


const Events := preload("res://engine/triggers/events.gd")


## A player becomes the monarch (CR 724.1); nothing happens if they are already.
func set_monarch(player_id: int) -> void:
	if state.monarch_id == player_id or int(state.no_monarch.get(player_id, -1)) == state.turn_number:
		return
	state.monarch_id = player_id
	executor.FarEffects.monarch_changed(self, player_id)
	Events.tell(self, "EV_MONARCH", {"player": player_id})


## A card drawn, or what comes instead of it (DrawRules; `used`: the replacements this draw had already).
func draw_card(player_id: int, used: Array = []) -> GameObject:
	var changed := DrawRules.about(self, player_id, used)
	if not changed.is_empty():
		return DrawRules.draw(self, player_id, changed, used)
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib == null:
		return null
	if lib.is_empty():
		state.players[player_id].drew_from_empty = true
		return null
	## "You draw cards from the bottom of your library rather than the top." (River Song)
	var from_below := RuleWords.standing(state, "draw_bottom").any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == player_id)
	var top_id := int(lib.object_ids[-1] if from_below else lib.object_ids[0])
	if state.objects.has(top_id):
		var top_obj: GameObject = state.objects[top_id]
		if top_obj.zone != EngineEnums.ZoneId.LIBRARY:
			return null
	var moved: GameObject = state.zones.move(top_id, EngineEnums.ZoneId.HAND, player_id)
	if moved != null:
		## (the first card of a player's own draw step, for "except the first one they draw in each of their draw steps")
		var step_draw: bool = state.step == EngineEnums.Step.DRAW and state.active_player_id == player_id and not state.players[player_id].drew_in_draw_step
		if step_draw:
			state.players[player_id].drew_in_draw_step = true
		state.log.append(EngineEnums.EventType.DRAW, player_id, {to_id = moved.object_id, nth = state.players[player_id].draws_this_turn + 1, step_draw = step_draw})
		moved.marks["drawn_turn"] = state.turn_number
		state.players[player_id].last_drawn = [state.turn_number, moved.object_id]
		kw.on_drawn(player_id, moved)
	return moved


## The draw step card (CR 504.1), taken when a manual-draw seat clicks its library.
func take_turn_draw(player_id: int) -> GameObject:
	if state == null or not state.draw_pending or state.active_player_id != player_id:
		return null
	state.draw_pending = false
	## Dredge (CR 702.52a) may replace the draw: the question is asked by a draw effect put on the stack and resolved
	## now. The card comes back as null while the game waits for the answer.
	if DrawRules.needs_entry(DrawRules.about(self, player_id)) or (interactive_seats.has(player_id) and kw != null and not kw.dredge_cards(player_id).is_empty()):
		var fx := AbilityEffect.new()
		fx.kind = &"DRAW"
		fx.params = {"n": 1, "who": "CONTROLLER"}
		put_synthetic(null, player_id, [fx], {})
		finish_top_resolution()
		if state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
			return null
		var hand: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
		return state.objects.get(int(hand.object_ids.back())) if hand != null and not hand.is_empty() else null
	var drawn := draw_card(player_id)
	if drawn == null and sba != null:
		sba.check(self)
	return drawn


func draw_n(player_id: int, n: int) -> Array:
	var out: Array = []
	for _i in n:
		var c := draw_card(player_id)
		if c == null:
			break
		out.append(c)
	return out


func return_hand_to_library(player_id: int) -> void:
	var hand: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
	if hand == null:
		return
	var ids: Array = hand.object_ids.duplicate()
	for oid in ids:
		state.zones.move(int(oid), EngineEnums.ZoneId.LIBRARY, player_id)
	shuffle_library(player_id)


func put_library_bottom(object_id: int, player_id: int) -> GameObject:
	var moved: GameObject = state.zones.move(object_id, EngineEnums.ZoneId.LIBRARY, player_id)
	if moved == null:
		return null
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib != null and lib.object_ids.has(moved.object_id):
		lib.object_ids.erase(moved.object_id)
		lib.object_ids.append(moved.object_id)
	return moved


## Undaunted (CR 702.125): this spell costs {1} less for each opponent.
func _undaunted(player_id: int, spell: GameObject) -> int:
	## (its own, or lent: "the next artifact creature spell you cast this turn has undaunted")
	if not has_keyword(spell, "Undaunted") and not kw.kw_of(spell).has("undaunted"):
		return 0
	var n := 0
	for p in state.players:
		if p.player_id != player_id and not p.lost:
			n += 1
	return n


## Last known power and toughness, recorded as a permanent leaves the battlefield.
## "Dinosaur spells you cast cost {1} less to cast": how much generic mana the player's permanents
## take off the cost of this spell (CR 601.2f).
func cost_reduction(player_id: int, spell: GameObject) -> int:
	if spell == null:
		return 0
	## Taxes (Thalia, Sphere of Resistance) count as a negative reduction: callers floor the generic part at 0 (CR 601.2f).
	var total := _own_discount(player_id, spell) + _affinity(player_id, spell) + _undaunted(player_id, spell) - cost_increase(player_id, spell) + CostChanges.generic(self, player_id, spell)
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	var sources: Array = bf.object_ids.duplicate()
	## Eminence (CR 207.2c): some commanders' statics also work from the command zone.
	var cz: Zone = state.zones.get_zone(EngineEnums.ZoneId.COMMAND, player_id)
	if cz != null:
		sources.append_array(cz.object_ids)
	for oid in sources:
		var src: GameObject = state.objects.get(oid)
		if src == null or src.controller_id != player_id or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "cost_reduction"):
				continue
			if src.zone == EngineEnums.ZoneId.COMMAND and not bool(ab.static_spec.get("command_zone", false)):
				continue
			var spec: Dictionary = ab.static_spec["cost_reduction"]
			var f: Variant = spec.get("filter", {})
			## "The second spell you cast each turn costs {2} less" (Alisaie): only if this would be that spell.
			if spec.has("nth") and _spells_cast_of_kind(player_id, str(spec.get("nth_kind", "spell"))) != int(spec["nth"]) - 1:
				continue
			if f is Dictionary and Query._matches(spell, src, f):
				## "... cost {1} less for each +1/+1 counter on ~" (Herald of War).
				var per_counter := str(spec.get("per_counter", ""))
				total += int(spec.get("amount", 1)) * (int(src.counters.get(per_counter, 0)) if per_counter != "" else 1)
				## "... for each 1 life your opponents have lost this turn" (Rakdos, Lord of Riots).
				if bool(spec.get("per_opp_life_lost", false)):
					total -= int(spec.get("amount", 1))
					for opp in state.players:
						if opp.player_id != player_id:
							total += int(spec.get("amount", 1)) * opp.life_lost_this_turn
	return total


## "Noncreature spells cost {1} more to cast." (Thalia), "Spells your opponents cast cost {1} more to cast." (Grand Arbiter),
## "Spells your opponents cast that target ~ cost {2} more to cast." (Icefall Regent): statics {"cost_increase": {amount,
## filter (a spell query), who ANY / YOU / OPPONENT (relative to the static's controller), targets_self}} on any permanent.
## "Spells your opponents cast that target ~ cost an additional 3 life to cast." (`life`): added up in tax_life each time this is asked.
var tax_life: int = 0


func cost_increase(player_id: int, spell: GameObject, mana_out = null) -> int:
	var total := 0
	tax_life = 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null or spell == null:
		return 0
	## who says so: [[permanent, Ability], ...], also what permanents were given in quotation marks (Callaphe)
	var said: Array = layers.handed_statics(state) if layers != null else []
	for oid in bf.sources():
		var teller: GameObject = state.objects.get(oid)
		if teller == null or teller.face_down or not (teller.definition is CardDefinition) or not ((teller.definition as CardDefinition).oracle_text.contains(" more to cast") \
				or (teller.definition as CardDefinition).oracle_text.contains(" life to cast")):
			continue
		for a in (layers.abilities_for(state, teller) if layers != null else (teller.definition as CardDefinition).abilities):
			if a is Ability and not str((a as Ability).ability_id).begins_with("granted_"):
				said.append([teller, a])
	for pair in said:
			var src: GameObject = pair[0]
			var ab := pair[1] as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "cost_increase"):
				continue
			var spec: Dictionary = ab.static_spec["cost_increase"]
			var who := str(spec.get("who", "ANY"))
			if (who == "YOU" and player_id != src.controller_id) or (who == "OPPONENT" and player_id == src.controller_id):
				continue
			var f: Variant = spec.get("filter", {})
			if f is Dictionary and not (f as Dictionary).is_empty():
				## (the filter is about the spell; "controller" is handled by `who`)
				var fq := (f as Dictionary).duplicate()
				fq.erase("controller")
				if not Query._matches(spell, spell, fq):
					continue
			if bool(spec.get("targets_self", false)) and not (_cast_source == spell.object_id and _cast_targets.has(src.object_id)):
				continue
			if mana_out != null and spec.has("mana"):
				mana_out.append(str(spec["mana"]))
			tax_life += int(spec.get("life", 0))
			total += int(spec.get("amount", 1))
	## "As long as ~ is on the stack, spells that target it cost {2} more to cast." (Kaervek's Torch)
	if _cast_source == spell.object_id:
		var there := {}
		for tid in _cast_targets:
			var on: StackEntry = AbilityExecutor.StackEffects.on_stack(self, int(tid))
			if on != null and not there.has(on.stack_id):
				there[on.stack_id] = true
				total += int(_toll_of(on))
	return total


## "~ costs 3 life more to cast for each target." (Phyrexian Purge), and what the taxes above take in life.
func life_to_cast(player_id: int, spell: GameObject) -> int:
	cost_increase(player_id, spell)
	var n := tax_life
	if spell != null and spell.definition is CardDefinition and _cast_source == spell.object_id:
		for a in (spell.definition as CardDefinition).abilities:
			if a is Ability and (a as Ability).static_spec.has("life_per_target"):
				n += int((a as Ability).static_spec["life_per_target"]) * _cast_targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET).size()
	return n


## Whether the spell targets what the cost change asks about. Before its targets are chosen a discount counts if something it could
## target is there (can it be afforded?), a tax doesn't.
func _cost_target_hit(want: Dictionary, spell: GameObject, src: GameObject, less: bool) -> bool:
	var zone := Query._zone_id(str(want.get("zone", "BATTLEFIELD")))
	var chosen := _cast_source == spell.object_id and not _cast_targets.is_empty()
	if not chosen and not less:
		return false
	## ("... that target you or a permanent you control")
	if bool(want.get("me", false)) and src != null and (not chosen or _cast_targets.has(TargetingManager.encode_player(src.controller_id))):
		return true
	## ("Spells you cast that target enchanted player": what the Aura is on)
	if bool(want.get("host", false)):
		return src != null and src.attached_to != 0 and (not chosen or _cast_targets.has(src.attached_to))
	## ("if it targets a spell or ability that targets a creature you control with power 7 or greater")
	if want.has("aims_at"):
		return state.stack is MagicStack and (state.stack as MagicStack).entries.any(func(e: Variant) -> bool:
			var on := e as StackEntry
			if chosen and not _cast_targets.any(func(t: Variant) -> bool: return int(t) == on.stack_id or int(t) == on.stack_id + TargetingManager.STACK_ID_BASE):
				return false
			return on.object_id != spell.object_id and AbilityExecutor.StackEffects.aimed(self, on, src, want["aims_at"]))
	var ids: Array = []
	if chosen:
		for t in _cast_targets:
			var id := int(t)
			if state.stack is MagicStack:
				for e in (state.stack as MagicStack).entries:
					if (e as StackEntry).kind == StackEntry.Kind.SPELL and ((e as StackEntry).stack_id == id or (e as StackEntry).stack_id == id - TargetingManager.STACK_ID_BASE):
						id = (e as StackEntry).object_id
						break
			ids.append(id)
	elif bool(want.get("self", false)):
		ids = [src.object_id]
	else:
		ids = state.objects.keys()
	for id2 in ids:
		var o: GameObject = state.objects.get(int(id2))
		if o == null:
			continue
		if bool(want.get("self", false)):
			if o.object_id == src.object_id:
				return true
		elif o.zone == zone and Query._matches(o, src, want.get("query", {})):
			return true
	return false


## Colored mana a tax adds to a spell's cost ("Black spells you cast cost {B} more to cast.", Andradite Leech; CR 601.2f).
func colored_tax(player_id: int, spell: GameObject) -> ManaCost:
	var parts: Array = []
	cost_increase(player_id, spell, parts)
	return ManaCost.parse("".join(PackedStringArray(parts))) if not parts.is_empty() else null


## What an activated ability costs in mana now (CR 602.2b, 601.2f): "This ability costs {1} less to activate for each legendary creature
## you control" and the permanents that change it ("Equip abilities you activate cost {1} less to activate", Training Grounds).
## `targets`: the ones chosen, or [] while they aren't yet (then a discount for targeting something counts when it could).
## An object's mana cost as something to pay; more than anybody has when it has none (CR 118.6). {X} in it is 0 (CR 107.3g).
static func card_price(o: GameObject) -> ManaCost:
	if o == null or not (o.definition is CardDefinition) or (o.definition as CardDefinition).is_land() or KeywordRules.unpriced(o.definition):
		return ManaCost.parse("{99999}")
	var cost := ManaCost.parse((o.definition as CardDefinition).mana_cost)
	cost.x = 0
	return cost


## The card whose mana cost an ability asks for: the one picked for its cost, else the first that could be.
func _card_to_pay(obj: GameObject, ab: Ability) -> int:
	if _cast_source == obj.object_id and _act_ability_id == ab.ability_id and _act_cost_picks.get("0") is Array and not (_act_cost_picks["0"] as Array).is_empty():
		return int((_act_cost_picks["0"] as Array)[0])
	var cards: Array = CostManager.AbilityCosts.pool(self, obj, ab, (ab.costs[0] as AbilityCost).part, -1)
	return int(cards[0]) if not cards.is_empty() else 0


func ability_mana(obj: GameObject, ab: Ability, targets: Array = [], pid: int = -1) -> ManaCost:
	var base := costs.mana_cost(ab)
	for own in ab.restrictions:
		## "Pay enchanted creature's mana cost: ..." (Merseine), "... and pay its mana cost: ..." about the card exiled for it (Back from the Brink)
		if own is Dictionary and ((own as Dictionary).has("host_cost") or (own as Dictionary).has("card_cost")):
			var shown: GameObject = state.objects.get(obj.attached_to) if (own as Dictionary).has("host_cost") else state.objects.get(_card_to_pay(obj, ab))
			base = card_price(shown)
	var cost := changed_ability_cost(pid if pid >= 0 else obj.controller_id, obj, ability_word(ab), base, targets, ab)
	for r in ab.restrictions:
		if cost != null and r is Dictionary and (r as Dictionary).has("x_only"):
			cost.x_only = str(r["x_only"])
		## "Spend only mana of the chosen color to activate this ability.": all of it is that color.
		if cost != null and r is Dictionary and (r as Dictionary).has("only_hue"):
			var hue := obj.chosen_color if str(r["only_hue"]) == "$chosen" else str(r["only_hue"])
			if hue in ["W", "U", "B", "R", "G"]:
				cost = cost.duplicate_cost()
				cost.set(hue.to_lower(), int(cost.get(hue.to_lower())) + cost.generic)
				cost.generic = 0
	return LooseMana.fit(self, pid if pid >= 0 else obj.controller_id, cost, obj, ab)


## The keyword an ability is written with ("Equip {2}", "Exhaust — ..."), lower case, or "".
static func ability_word(ab: Ability) -> String:
	var low := ab.text.to_lower()
	for w in ["equip", "exhaust", "boast", "power-up", "crew", "reconfigure", "channel"]:
		if low.begins_with(w):
			return w
	return ""


## Keyword costs that aren't activated abilities: only "Flashback costs you pay cost {2} less" and the like change them.
const NOT_ABILITIES := ["flashback", "buyback", "dash", "blitz", "morph", "megamorph", "disguise", "foretell", "kicker", "escape", "madness", "evoke", "plot", "warp",
	"overload", "bestow", "suspend", "unlock"]
var _act_changers_key: Array = []
var _act_changers: Array = []


var _loose_key: Array = []
var _loose: Array = []


## Objects on the battlefield that let someone spend mana as though it were of any color (LooseMana), kept the same way.
func loose_sources() -> Array:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if state != null and state.zones != null and layers != null else null
	if bf == null:
		return []
	var key := [bf.object_ids.hash(), state.log.size(), state.get_instance_id()]
	if key != _loose_key:
		_loose_key = key
		_loose = bf.sources().filter(func(id: int) -> bool:
			var o: GameObject = state.objects.get(id)
			return o != null and not o.face_down and o.definition is CardDefinition and not LayerManager.loose_of(o.definition as CardDefinition).is_empty())
	return _loose


## Objects on the battlefield with a static that changes what abilities cost (looked up again when anything has happened).
## The X a player means to cast a spell with, while it's asked whether they may (Bans).
var x_asked: int = 0
## The loyalty counters the last loyalty ability's cost took off (triggers' `removed_min`).
var loyalty_spent: int = 0


func _ability_cost_changers() -> Array:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return []
	var key := [bf.object_ids.hash(), state.log.size(), state.get_instance_id()]
	if key != _act_changers_key:
		_act_changers_key = key
		_act_changers = []
		for oid in bf.sources():
			var o: GameObject = state.objects.get(oid)
			if o == null or o.face_down or not (o.definition is CardDefinition):
				continue
			for a in (o.definition as CardDefinition).abilities:
				if a is Ability and (a as Ability).kind == &"STATIC" and (a as Ability).speaks(o, "act_cost"):
					_act_changers.append(int(oid))
					break
	return _act_changers


func changed_ability_cost(pid: int, obj: GameObject, word: String, cost: ManaCost, targets: Array = [], ab: Ability = null) -> ManaCost:
	if obj == null or cost == null:
		return cost
	var more := 0
	var off := 0
	var colored := ""
	var floor_one := false
	var gone := false
	if ab != null:
		for r in ab.restrictions:
			if r is Dictionary and (r as Dictionary).has("cost_change"):
				var own: Dictionary = (r as Dictionary)["cost_change"]
				var n := _ability_change(own, pid, obj, obj, word, targets, ab)
				more += maxi(0, n)
				off += maxi(0, -n)
				if n < 0:
					colored += str(own.get("colored", ""))
	for sid in _ability_cost_changers():
		var src: GameObject = state.objects.get(sid)
		if src == null or src.phased_out or (layers != null and layers.loses_abilities(state, src)):
			continue
		for a in _active_abilities(src):
			var sab := a as Ability
			if sab == null or sab.kind != &"STATIC" or not sab.speaks(src, "act_cost"):
				continue
			var spec: Dictionary = sab.static_spec["act_cost"]
			## "You may pay {0} rather than pay the equip cost of the first equip ability you activate during each of your turns."
			if bool(spec.get("free", false)):
				if pid == src.controller_id and (spec["kw"] as Array).has(word) and int(state.players[pid].turn_facts.get(str(spec["first"]) if spec["first"] is String else "equips", 0)) == 0 \
						and (not spec.has("condition") or layers.condition_met(state, src, spec["condition"])):
					cost = ManaCost.parse("{0}")
					gone = true
				continue
			var n2 := _ability_change(spec, pid, obj, src, word, targets, ab)
			more += maxi(0, n2)
			off += maxi(0, -n2)
			if n2 < 0 and bool(spec.get("min_one", false)):
				floor_one = true
	## Power-up (CR 702.193a): reduced by the permanent's mana cost if it entered this turn.
	var entered := ab != null and ab.restrictions.has("POWER_UP") and obj.entered_turn == state.turn_number and obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	if more == 0 and off == 0 and colored == "" and not entered and not gone:
		return cost
	var out := cost.duplicate_cost()
	out.generic += more
	if entered and obj.definition is CardDefinition and not obj.is_token:
		out = out.minus(ManaCost.parse((obj.definition as CardDefinition).mana_cost))
	var had := out.cmc()
	out = out.less(off, colored)
	## "This effect can't reduce the mana in that cost to less than one mana."
	if floor_one and out.cmc() < 1 and had >= 1:
		out.generic = 1
	return out


## One change to what an ability of `obj` costs: how much more (or less, negative), 0 when it isn't about that ability.
func _ability_change(spec: Dictionary, pid: int, obj: GameObject, src: GameObject, word: String, targets: Array, ab: Ability) -> int:
	var who := str(spec.get("who", "ANY"))
	if (who == "YOU" and pid != src.controller_id) or (who == "OPPONENT" and pid == src.controller_id):
		return 0
	if spec.has("kw"):
		if not (spec["kw"] as Array).has(word):
			return 0
	elif word in NOT_ABILITIES:
		return 0
	if bool(spec.get("loyalty", false)) and (ab == null or not ab.restrictions.has("LOYALTY")):
		return 0
	## ("The first activated ability of an artifact you activate each turn")
	if spec.has("first") and int(state.players[pid].turn_facts.get(str(spec["first"]), 0)) > 0:
		return 0
	if bool(spec.get("not_mana", false)) and ab != null and ab.is_mana():
		return 0
	match str(spec.get("source", "")):
		"SELF":
			if obj != src:
				return 0
		"OTHER":
			if obj == src:
				return 0
		"HOST":
			if obj.object_id != src.attached_to:
				return 0
	if spec.has("of") and not Query._matches(obj, src, spec["of"]):
		return 0
	if spec.has("zone") and Query._zone_id(str(spec["zone"])) != obj.zone:
		return 0
	if not spec.has("zone") and spec.has("of") and obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return 0
	if spec.has("condition") and not layers.condition_met(state, src, spec["condition"]):
		return 0
	var less := bool(spec.get("less", true))
	var ids := targets.filter(func(t) -> bool: return int(t) != TargetingManager.NO_TARGET)
	if ids.is_empty() and (spec.has("targets") or bool(spec.get("by_target", false))) and ab != null and not ab.targets.is_empty() and less:
		ids = targeting.legal_ids(self, ab.targets[0], obj.object_id)
	if spec.has("targets"):
		var want: Dictionary = spec["targets"]
		ids = ids.filter(func(t) -> bool:
			var o: GameObject = state.objects.get(int(t))
			if o == null:
				return false
			if want.has("is"):
				return o == src if str(want["is"]) == "SELF" else o.object_id == src.attached_to
			return Query._matches(o, src, want.get("query", {})))
		if ids.size() < int(want.get("min", 1)):
			return 0
	var n := 0
	var raw: Variant = spec.get("amount", 0)
	if bool(spec.get("by_target", false)):
		for id in ids:
			n = maxi(n, _amount_with(src, raw, [int(id)]))
	else:
		n = _amount_with(src, raw, ids)
	return -maxi(0, n) if less else maxi(0, n)


func _amount_with(src: GameObject, raw: Variant, targets: Array) -> int:
	if not (raw is Dictionary):
		return int(raw)
	var e := StackEntry.new()
	e.source_id = src.object_id
	e.controller_id = src.controller_id
	e.targets = targets
	return executor._value(self, e, src, raw)


## Affinity for artifacts / creatures / lands ... (CR 702.41): costs {1} less for each such permanent you control.
func _affinity(player_id: int, spell: GameObject) -> int:
	if not (spell.definition is CardDefinition):
		return 0
	var kinds: Array = kw.kw_of(spell).get("affinity", [])
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if kinds.is_empty() or bf == null:
		return 0
	var n := 0
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != player_id:
			continue
		## (each affinity line counts by itself, CR 702.41b)
		for q in kinds:
			if Query._matches(o, spell, q as Dictionary):
				n += 1
	return n


## "This spell costs {2} less to cast if it targets a Dinosaur you control." While you are casting it the
## chosen targets decide; before that (is it castable?) it counts when some legal target would qualify.
func _own_discount(player_id: int, spell: GameObject) -> int:
	if not (spell.definition is CardDefinition):
		return 0
	var total := 0
	for a0 in (spell.definition as CardDefinition).abilities:
		## "~ costs {3} less to cast if you've gained 3 or more life this turn" / "... for each creature you control".
		var ab0 := a0 as Ability
		if ab0 != null and ab0.kind == &"STATIC" and ab0.speaks(spell, "cost_reduction_self"):
			var cs: Dictionary = ab0.static_spec["cost_reduction_self"]
			## Ghalta, Primal Hunger: "costs {X} less to cast, where X is the total power of creatures you control."
			if bool(cs.get("total_power", false)):
				var bf_tp: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
				if bf_tp != null:
					for tp_id in bf_tp.object_ids:
						var tp_o: GameObject = state.objects.get(tp_id)
						if tp_o != null and tp_o.controller_id == player_id and _is_creature_now(tp_o):
							total += maxi(0, power_of(tp_o))
				continue
			## The Great Henge / Ghalta the Immovable: "costs {X} less, where X is the greatest power / toughness among creatures you control".
			if cs.has("greatest"):
				var gbest := 0
				var gbf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
				for gid in (gbf.object_ids if gbf != null else []):
					var go: GameObject = state.objects.get(gid)
					if go != null and go.controller_id == player_id and _is_creature_now(go):
						gbest = maxi(gbest, power_of(go) if str(cs["greatest"]) == "power" else _toughness_of(go))
				total += gbest
				continue
			if bool(cs.get("party", false)):
				total += int(cs.get("amount", 1)) * party_size(player_id)
			elif cs.has("per"):
				total += int(cs.get("amount", 1)) * Query.count_objects(state, spell, cs["per"])
			elif layers.condition_met(state, spell, cs.get("condition", {})):
				total += int(cs.get("amount", 1))
	for a in (spell.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"STATIC" or not ab.speaks(spell, "cost_reduction_if_target"):
			continue
		var spec: Dictionary = ab.static_spec["cost_reduction_if_target"]
		var q: Dictionary = spec.get("query", {})
		var hit := false
		if _cast_source == spell.object_id and not _cast_targets.is_empty():
			for tid in _cast_targets:
				var t: GameObject = state.objects.get(int(tid))
				if t != null and Query._matches(t, spell, q):
					hit = true
		elif _cast_source != spell.object_id:
			## Before targets are chosen (can it be afforded?): some permanent it could target matches. The query says whose
			## ("a Dinosaur you control" has controller SOURCE_CONTROLLER; "a tapped creature" is anyone's).
			var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
			if bf != null:
				for oid in bf.object_ids:
					var t2: GameObject = state.objects.get(oid)
					if t2 != null and Query._matches(t2, spell, q):
						hit = true
						break
		if hit:
			total += int(spec.get("amount", 0))
	return total


## Whether that spell targets something like `q`: what was chosen for it, or before that whether it could.
func aims_at(spell: GameObject, q: Dictionary) -> bool:
	var chosen := _cast_source == spell.object_id and not _cast_targets.is_empty()
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if not chosen and (not (spell.definition is CardDefinition) or not (spell.definition as CardDefinition).abilities.any(func(a: Variant) -> bool:
			return a is Ability and (a as Ability).kind == &"SPELL" and (a as Ability).targets.any(func(t: Dictionary) -> bool: return str(t.get("kind", "")) in ["PERMANENT", "ANY_TARGET", "CREATURE"]))):
		return false
	for id in (_cast_targets if chosen else Array(bf.object_ids)):
		var o: GameObject = state.objects.get(int(id))
		if o != null and Query._matches(o, spell, q):
			return true
	return false


## Strive (CR 207.2c): "This spell costs {1}{U} more to cast for each target beyond the first." "" when it has none.
func _strive_cost(spell: GameObject) -> String:
	if spell == null or not (spell.definition is CardDefinition):
		return ""
	return str((spell.definition as CardDefinition).kw().get("strive", ""))


## How many targets beyond the first the spell being cast has now.
func strive_extra(spell: GameObject) -> int:
	if _cast_source != spell.object_id:
		return 0
	var n := 0
	for t in _cast_targets:
		if int(t) != TargetingManager.NO_TARGET:
			n += 1
	return maxi(0, n - 1)


## The total mana value of what the spell being cast targets now.
func aimed_worth() -> int:
	var n := 0
	for t in _cast_targets:
		if int(t) != TargetingManager.NO_TARGET and state.objects.has(int(t)):
			n += mana_value(state.objects[int(t)])
	return n


func _has_target_discount(spell: GameObject) -> bool:
	if spell == null or not (spell.definition is CardDefinition):
		return false
	if KeywordRules.CastCosts.weighs_targets(spell.definition):
		return true
	for a in (spell.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).kind == &"STATIC" and ((a as Ability).speaks(spell, "cost_reduction_if_target") or (a as Ability).static_spec.has("life_per_target")):
			return true
	return false


## Whether aiming the spell being cast at `tid` too would cost more life than its caster can pay ("... that target ~ cost an additional 3 life
## to cast", "~ costs 3 life more to cast for each target").
func _aim_too_dear(tid: int) -> bool:
	var spell: GameObject = state.objects.get(_cast_source)
	if _act_ability_id != &"" or spell == null or not (_battlefield_text_has(" life to cast") or _has_target_discount(spell)):
		return false
	var pid := int(state.awaiting.get("player_id", spell.controller_id))
	## ("collect evidence X": more than the cards in that graveyard are worth)
	if KeywordRules.CastCosts.weighs_targets(spell.definition as CardDefinition) and state.objects.has(tid):
		var there := 0
		for gid in state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids:
			there += mana_value(state.objects[gid]) if int(gid) != spell.object_id else 0
		if aimed_worth() + mana_value(state.objects[tid]) > there:
			return true
	_cast_targets.append(tid)
	var owed := life_to_cast(pid, spell)
	_cast_targets.pop_back()
	return owed > 0 and (cant_pay_with("life") or not state.players[pid].can_pay(owed + int(_cast_plan.get("life", 0))))


## Spells of a kind ("spell", "creature spell", "noncreature spell", "instant or sorcery spell") the player cast this turn.
func _spells_cast_of_kind(player_id: int, kind: String) -> int:
	if player_id < 0 or player_id >= state.players.size():
		return 0
	var n := 0
	for types in state.players[player_id].spells_this_turn:
		var ts: Array = types if types is Array else []
		match kind:
			"creature spell":
				if ts.has("creature"):
					n += 1
			"noncreature spell":
				if ts.has("noncreature"):
					n += 1
			"instant or sorcery spell":
				if ts.has("instant") or ts.has("sorcery"):
					n += 1
			_:
				n += 1
	return n


## Your party (CR 700.8): up to one each of Cleric, Rogue, Warrior and Wizard among the creatures you control; a creature with
## several of those types fills one slot, chosen to make the party as big as it can be.
func party_size(player_id: int) -> int:
	const ROLES := ["Cleric", "Rogue", "Warrior", "Wizard"]
	var masks: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != player_id or not _is_creature_now(o):
			continue
		var tl := str(layers.snapshot(state, o).get("type_line", "")) if layers != null else ((o.definition as CardDefinition).type_line if o.definition is CardDefinition else "")
		var words := Query._subtype_words(tl)
		var mask := 0
		for i in ROLES.size():
			if words.has(ROLES[i]) or (layers != null and layers.every_type(state, o)):
				mask |= 1 << i
		if mask != 0:
			masks.append(mask)
	## Four roles: try every way of giving creatures distinct roles (small, exact).
	var best := 0
	for assign in 16:
		## `assign` = the set of roles to fill; it works if the creatures can cover them one each.
		var need: Array = []
		for i in 4:
			if assign & (1 << i):
				need.append(1 << i)
		if need.size() <= best:
			continue
		if _cover_roles(need, masks, 0, []):
			best = need.size()
	return best


func _cover_roles(need: Array, masks: Array, i: int, used: Array) -> bool:
	if i >= need.size():
		return true
	for k in masks.size():
		if used.has(k) or (int(masks[k]) & int(need[i])) == 0:
			continue
		used.append(k)
		if _cover_roles(need, masks, i + 1, used):
			return true
		used.pop_back()
	return false


## The entry resolving, or whose targets are being chosen or checked: its X and what set it off count for amounts.
var amount_entry: StackEntry = null
## The damage being dealt can't be prevented: the effect dealing it says so (_unpreventable).
var sure_damage: bool = false
## (nor dealt to anything else instead: "that damage can't be prevented or dealt instead to another permanent or player")
var stuck_damage: bool = false
## What is destroyed now can't be regenerated (CR 701.19c).
var no_regeneration: bool = false


## "Nontoken creatures you control enter as a copy of enchanted creature." (statics `others_enter_as`): what `obj` enters as a copy of. The
## newest one when there are several (its controller would choose, CR 616.1).
func enters_as(obj: GameObject) -> GameObject:
	var out: GameObject = AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.WrenEffects.mirrored(self, obj)
	if out != null:
		return out
	for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var src: GameObject = state.objects.get(oid)
		if src == null or src == obj or src.phased_out or src.face_down or not (src.definition is CardDefinition):
			continue
		for ab in (src.definition as CardDefinition).abilities:
			if not (ab is Ability) or not (ab as Ability).static_spec.has("others_enter_as") or layers.loses_abilities(state, src):
				continue
			var rule: Dictionary = (ab as Ability).static_spec["others_enter_as"]
			var model: GameObject = src if str(rule["of"]) == "SELF" else state.objects.get(src.attached_to)
			if model == null or model == obj or model.face_down or model.zone != EngineEnums.ZoneId.BATTLEFIELD or not Query._matches(obj, src, rule["query"]):
				continue
			if out == null or src.timestamp > out.timestamp:
				out = model
	return out


## Whether a condition holds now, from the side of `src` ("If you attacked this turn, you may have ~ enter as a copy of ...").
func condition_now(src: GameObject, cond: Dictionary) -> bool:
	return layers != null and layers.condition_met(state, src, cond)


## An amount as it is now ({"expr": ...}, AbilityExecutor._value), from the side of `src`: a target's limit, a cost.
## The name of the card or spell the waiting ability is about ("target card with the same name as that spell"); "?" when there is none.
func name_now(src: GameObject) -> String:
	if amount_entry == null:
		return "?"
	var said := AbilityExecutor.SearchEffects._name_meant(self, amount_entry, src, "EVENT")
	return said if said != "" else "?"


func amount_now(src: GameObject, raw: Variant) -> int:
	if not (raw is Dictionary):
		return int(raw)
	if amount_entry != null and (src == null or src.object_id == amount_entry.source_id or src.object_id == amount_entry.object_id
			or (not state.objects.has(amount_entry.source_id) and src.zone != EngineEnums.ZoneId.BATTLEFIELD)):
		return executor._value(self, amount_entry, src if src != null else state.objects.get(amount_entry.source_id), raw)
	if src == null:
		return 0
	var e := StackEntry.new()
	e.source_id = src.object_id
	e.controller_id = src.controller_id if src.controller_id >= 0 else src.owner_id
	e.ctx = {"x": x_of(src)}
	## (Comet Storm: "another target for each time this spell was kicked", asked while it's being cast)
	if _cast_source == src.object_id and _act_ability_id == &"" and _cast_plan.has("kicks"):
		e.ctx["kicked"] = int(_cast_plan["kicks"])
	if _cast_source == src.object_id and _act_ability_id == &"":
		e.ctx["add_ns"] = _cast_plan.get("add_ns", [])
	elif not paid_ns.is_empty():
		e.ctx["add_ns"] = paid_ns
	return executor._value(self, e, src, raw)


var _naming_x := false


## The X of a spell or ability (CR 107.3): the one named while it's being cast or activated, else the one it was cast with. For a
## card not being cast yet: the largest that can be paid.
func x_of(src: GameObject) -> int:
	if src == null:
		return 0
	if _cast_source == src.object_id:
		if _act_ability_id != &"":
			## ("X is the number of sleight counters on ~": what X is can't be asked while working X out)
			if _naming_x:
				return 0
			var ab := _ability_on(src, _act_ability_id)
			return _act_x_wanted if _act_x_wanted >= 0 else (max_x_of_ability(src.controller_id, src, ab) if ab != null else 0)
		return int(_cast_plan.get("x", src.x_paid))
	if src.zone != EngineEnums.ZoneId.BATTLEFIELD and src.zone != EngineEnums.ZoneId.STACK and src.definition is CardDefinition \
			and kw.asks_x(src.definition as CardDefinition):
		var xs := kw.x_choices(src.controller_id, src)
		return int(xs[0]) if not xs.is_empty() else 0
	return src.x_paid


## A permanent's, spell's or card's mana value: 0 face down, the X a spell was cast with counted (CR 202.3e).
static func mana_value(o: GameObject) -> int:
	if o == null or o.face_down or not (o.definition is CardDefinition):
		return 0
	var def := o.definition as CardDefinition
	return def.cmc + (o.x_paid * def.mana_cost.count("{X}") if o.zone == EngineEnums.ZoneId.STACK else 0)


## The generic-and-colored cost to cast `spell` right now (commander tax and reductions included).
func effective_cost(player_id: int, spell: GameObject, extra_generic: int = 0) -> ManaCost:
	var def: CardDefinition = spell.definition as CardDefinition if spell != null and spell.definition is CardDefinition else null
	var cost := ManaCost.for_card(def.mana_cost if def else "", int(def.cmc) if def else 0)
	cost.generic += extra_generic
	cost.generic = maxi(0, cost.generic - cost_reduction(player_id, spell))
	var ctax := colored_tax(player_id, spell)
	if ctax != null:
		cost.absorb(ctax)
	return CostChanges.colored(self, player_id, spell, cost)


## Whether it's the only creature attacking, or the only one blocking (CR 506.5).
func _fights_alone(obj: GameObject) -> bool:
	if not (state.combat is CombatState):
		return false
	var cs := state.combat as CombatState
	if cs.attacker_ids.has(obj.object_id):
		return cs.attacker_ids.size() == 1
	var stands := {}
	for a in cs.blockers:
		for b in cs.blockers[a]:
			if int(b) != 0:
				stands[int(b)] = true
	return stands.size() == 1 and stands.has(obj.object_id)


func _lki(obj: GameObject) -> Dictionary:
	var damaged_by: Array = []
	if int(obj.marks.get("damaged_by_turn", -1)) == state.turn_number:
		damaged_by = (obj.marks.get("damaged_by", {}) as Dictionary).keys()
	return {gone_for = str(obj.marks.get("gone_for", "")), power = power_of(obj), toughness = toughness_of(obj), counters = obj.counters.duplicate(), damaged_by = damaged_by, creature = is_creature_now(obj), alone = _fights_alone(obj), base_power = layers.snapshot(state, obj).get("base_power") if layers != null and is_creature_now(obj) else null,
		## (its types, colors, keywords and abilities: a land that was a creature, a creature that had lost its abilities)
		now = layers.snapshot(state, obj), colors = obj.colors_now(), abilities = layers.abilities_for(state, obj)}


func resolve_top() -> void:
	finish_top_resolution()


func finish_top_resolution() -> void:
	if not (state.stack is MagicStack) or (state.stack as MagicStack).is_empty():
		return
	var top_ctx: Dictionary = (state.stack as MagicStack).top().ctx
	var done: bool = (state.stack as MagicStack).resolve_top(self)
	if not done:
		return
	if not state.restart.is_empty():
		AbilityExecutor.Gannet.restart(self)
		return
	if do_at_once():
		return
	if state.end_turn_requested:
		state.end_turn_requested = false
		process_zone_events()
		turn.end_the_turn()
		return
	if state.end_combat_requested:
		state.end_combat_requested = false
		process_zone_events()
		turn.end_the_combat()
		return
	process_zone_events()
	if asking():
		return
	var sba_pending: bool = sba != null and sba.check(self)
	process_zone_events()
	if sba_pending or asking():
		return
	## (sectors to be chosen: before anybody gets priority)
	if do_at_once():
		return
	priority.give(state, int(top_ctx.get("back_to", state.active_player_id)))


## A choice made "as" something happens (KeywordRules.turn_up_now) is on top of the stack: it's settled now, nobody gets priority first.
func do_at_once() -> bool:
	var top_now: StackEntry = (state.stack as MagicStack).top() if state.stack is MagicStack else null
	if top_now == null or not bool(top_now.ctx.get("at_once", false)) or state.resolving > 0:
		return false
	finish_top_resolution()
	return true


## Looks at zone changes since the last check: permanents that entered the battlefield fire their
## "when ~ enters" triggers (CR 603.6a), and a permanent that left returns what it exiled "until it
## leaves the battlefield" (CR 610.3). Run after every action and every resolution.
## What has happened so far is seen before the state checks change anything (damage by a creature that is about to die; an Aura still on the
## creature that just died), so its triggers fire (CR 603.6, 704.3).
func tell_events() -> void:
	if state.log != null and state.log.seq() != _zone_seq:
		process_zone_events()


func process_zone_events() -> void:
	_tell_zone_events()
	AbilityExecutor.DipperEffects.MerlinEffects.OspreyEffects.AvocetEffects.GannetEffects.tell_stack(self)
	## A spell or ability that is still resolving (it waits for an answer) stays on top: what it made trigger waits under it until it has
	## finished (CR 603.3, 608.2), else its question could never be answered.
	if asking() and state.stack is MagicStack:
		var waiting := (state.pending_decision as PlayerDecision).stack_id
		var on := (state.stack as MagicStack).entries
		for i in on.size() - 1:
			if (on[i] as StackEntry).stack_id == waiting:
				on.append(on.pop_at(i))
				break


## A permanent that has left the battlefield, as it last was: {old, lki} of its zone change, {} when it hasn't left (or long ago).
func as_it_left(object_id: int) -> Dictionary:
	for i in range(state.log.events.size() - 1, maxi(-1, state.log.events.size() - 400), -1):
		var ev := state.log.events[i] as GameEvent
		if ev != null and ev.type == EngineEnums.EventType.ZONE_CHANGE and int(ev.payload.get("from_id", -1)) == object_id and ev.payload.get("old") is GameObject:
			return {"old": ev.payload["old"], "lki": ev.payload.get("lki", {})}
	return {}


func _tell_zone_events() -> void:
	if state == null or state.log == null:
		return
	## (a permanent is still entering: nothing else happens before that choice is made)
	if asking() and state.stack is MagicStack and not (state.stack as MagicStack).is_empty() and bool((state.stack as MagicStack).top().ctx.get("as_enters", false)):
		return
	if _choosing_where():
		return
	if triggers != null:
		triggers.check_state(self)
		_check_tap_changes()
		_check_counters_lost()
	var guard := 0
	while guard < 20:
		guard += 1
		var events: Array = state.log.since(_zone_seq)
		if events.is_empty():
			return
		_zone_seq = state.log.seq()
		happened = events
		for ev in events:
			var e := ev as GameEvent
			if e == null:
				continue
			if e.type == EngineEnums.EventType.ZONE_CHANGE:
				var p: Dictionary = e.payload
				if int(p.get("to_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD and _choosing_as_it_enters(state.objects.get(int(p.get("to_id", 0)))):
					_zone_seq = e.seq - 1
					return
				if int(p.get("from_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD:
					_release_exiled_with(int(p.get("from_id", 0)))
					_recover_triggers(p)
			if triggers != null:
				telling = e
				triggers.on_event(self, e)
				telling = null


## Whether a player has a question to answer before anything else can happen.
func asking() -> bool:
	return state.mode == EngineEnums.EngineMode.AWAITING_DECISION and state.pending_decision is PlayerDecision


## "As ~ enters, choose a color / a creature type / a card name" (CR 614.12a) isn't a trigger: nobody can respond to it. For a spell it was
## chosen as the spell resolved (AbilityExecutor); for a land, a token or a card put onto the battlefield it's chosen before anything
## that happens because it entered. True while that choice is still open.
func _choosing_as_it_enters(obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD or bool(obj.marks.get("as_chosen", false)) or executor == null:
		return false
	var choices := AbilityExecutor.as_enters(obj)
	if choices.is_empty():
		return false
	var asks := interactive_seats.has(obj.controller_id)
	if asks and (state.resolving > 0 or asking() or state.mode in [EngineEnums.EngineMode.CASTING, EngineEnums.EngineMode.ACTIVATING, EngineEnums.EngineMode.PAYING_COSTS]):
		return true
	obj.marks["as_chosen"] = true
	var entry := StackEntry.new()
	entry.stack_id = state.next_stack_id
	state.next_stack_id += 1
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.source_id = obj.object_id
	entry.controller_id = obj.controller_id
	entry.effects = choices
	entry.ctx = {"as_enters": true}
	var stack := state.stack as MagicStack
	stack.push(entry)
	if executor.resolve(self, entry):
		stack.remove_by_stack_id(entry.stack_id)
		return false
	return true


## Permanents tapped or untapped since the last look fire "becomes tapped" / "becomes untapped" triggers. Only permanents
## that something is listening to are tracked, so the cost stays small.
var _tap_seen: Dictionary = {}


## What counters came off permanents since the last look, noted for the player who controlled them ("if an oil counter was removed from a
## permanent you controlled this turn").
var _counters_seen: Dictionary = {}


func _check_counters_lost() -> void:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if state.zones != null else null
	if bf == null:
		return
	var now := {}
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null:
			continue
		if _counters_seen.has(oid):
			var had: Dictionary = _counters_seen[oid][1]
			for what in had:
				var off := int(had[what]) - int(o.counters.get(what, 0))
				if off > 0:
					note_fact(int(_counters_seen[oid][0]), "took_off_" + str(what), off)
		if not o.counters.is_empty():
			now[oid] = [o.controller_id, o.counters.duplicate()]
	_counters_seen = now


func _check_tap_changes() -> void:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if state.zones != null else null
	if bf == null:
		return
	if not _anyone_listens_to_taps(bf):
		_tap_seen.clear()
		return
	var now := {}
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null:
			continue
		now[oid] = o.tapped
		if _tap_seen.has(oid) and bool(_tap_seen[oid]) != o.tapped:
			triggers.fire_tap_change(self, o, o.tapped)
	_tap_seen = now


func _anyone_listens_to_taps(bf: Zone) -> bool:
	## (an ability something else gives counts too, and so does an emblem's)
	if layers != null and (layers.statics_give(state, "TAPPED") or layers.statics_give(state, "UNTAPPED")):
		return true
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		var ons: Dictionary = layers.trigger_ons(o.definition as CardDefinition) if layers != null else {}
		if ons.has("TAPPED") or ons.has("UNTAPPED") or (layers != null and (layers.effects_give(state, o, "TAPPED") or layers.effects_give(state, o, "UNTAPPED"))):
			return true
	return false


## Recover (CR 702.59): when a creature is put into its owner's graveyard from the battlefield, each card with recover
## in that graveyard triggers; its owner pays the cost to return it to hand or it is exiled (KeywordActions RECOVER).
func _recover_triggers(p: Dictionary) -> void:
	if int(p.get("to_zone", -1)) != EngineEnums.ZoneId.GRAVEYARD:
		return
	var dead: GameObject = state.objects.get(int(p.get("to_id", 0)))
	if dead == null or dead.is_token or not (dead.definition is CardDefinition) or not (dead.definition as CardDefinition).is_creature():
		return
	var gy: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, dead.owner_id)
	if gy == null:
		return
	for gid in gy.object_ids.duplicate():
		var g: GameObject = state.objects.get(int(gid))
		if g == null or not (g.definition is CardDefinition):
			continue
		var rc := str(kw.kw_of(g).get("recover", ""))
		if rc == "":
			continue
		var fx := AbilityEffect.new()
		fx.kind = &"RECOVER"
		fx.params = {"cost": rc}
		put_synthetic(g, dead.owner_id, [fx], {})


## Cards a permanent exiled until it leaves the battlefield come back under their owner's control.
func _release_exiled_with(source_id: int) -> void:
	if not state.exile_links.has(source_id):
		return
	var ids: Array = state.exile_links[source_id]
	state.exile_links.erase(source_id)
	for oid in ids:
		var obj: GameObject = state.objects.get(int(oid))
		if obj != null and obj.zone == EngineEnums.ZoneId.EXILE:
			## (to the zone it was exiled from, CR 610.3a: the hand for Kitesail Freebooter)
			var more: Dictionary = obj.marks.get("back_with", {})
			var home: GameObject = state.zones.move(obj.object_id, int(obj.marks.get("return_zone", EngineEnums.ZoneId.BATTLEFIELD)), obj.owner_id)
			if home != null and home.zone == EngineEnums.ZoneId.BATTLEFIELD and not more.is_empty() and home.controller_id == int(more["pid"]):
				for name in more["counters"]:
					add_counters(home, str(name), int(more["counters"][name]), int(more["pid"]))


func _submit_pass(action: GameAction) -> SubmitResult:
	return priority.submit_pass(self, action)


func _submit_play_land(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		r.error = "not in priority"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	if not _can_play_land(action.player_id):
		r.error = "cannot play a land"
		return r
	var obj: GameObject = state.objects.get(action.object_id)
	var land_ok := obj != null and obj.controller_id == action.player_id and obj.zone == EngineEnums.ZoneId.HAND
	var exile_land := obj != null and obj.zone == EngineEnums.ZoneId.EXILE and can_play_from_exile(action.player_id, obj)
	var top_land := obj != null and (can_play_from_top(action.player_id, obj) or can_play_from_graveyard(action.player_id, obj) \
		or (obj.zone == EngineEnums.ZoneId.GRAVEYARD and not PlayEffects.allowed(self, action.player_id, obj).is_empty()) or _their_hand(action.player_id).has(obj.object_id))
	if not land_ok and not exile_land and not top_land:
		r.error = "land not in hand"
		return r
	if not _is_land(obj):
		r.error = "not a land"
		return r
	if Bans.forbids_land(self, action.player_id, obj):
		r.error = "you can't play lands"
		return r
	var by_leave := PlayEffects.allowed(self, action.player_id, obj)
	PlayEffects.used(by_leave)
	var played_from := obj.zone
	var zone_riders := KeywordRules.OwnCasts.ZoneCasts.play_land(self, action.player_id, obj) if top_land and not _plain_from(action.player_id, obj) else []
	if action.extra.has("toll_picks"):
		obj.marks["toll_picks"] = action.extra["toll_picks"]
	## (a land another player owns, exiled with "you may play it", is played under your control)
	state.playing_land = true
	var moved: GameObject = state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, action.player_id)
	if moved == null:
		state.playing_land = false
		r.error = "move failed"
		return r
	if bool(by_leave.get("land_tapped", false)) and moved.zone == EngineEnums.ZoneId.BATTLEFIELD:
		land_tapped(moved)
	_tell_zone_events()
	state.playing_land = false
	note_land_played(action.player_id)
	if played_from != EngineEnums.ZoneId.HAND:
		note_fact(action.player_id, "from_elsewhere")
	if played_from == EngineEnums.ZoneId.EXILE:
		note_fact(action.player_id, "exile_played")
	if moved.zone == EngineEnums.ZoneId.BATTLEFIELD:
		KeywordRules.OwnCasts.ZoneCasts.landed(self, moved, zone_riders)
	## "Whenever you play a land" (CR 305.1): playing it, not putting it onto the battlefield.
	if triggers != null:
		triggers.fire_any_player_event(self, "LAND_PLAYED", action.player_id, {object_id = moved.object_id, played_from = played_from})
		if by_leave.has("then") and not bool((by_leave["then"] as Dictionary).get("cast", false)):
			PlayEffects.and_then(self, by_leave, moved, action.player_id)
		if not land_ok:
			triggers.fire_any_player_event(self, "LAND_PLAYED_ELSEWHERE", action.player_id, {object_id = moved.object_id})
	r.ok = true
	return r


## The mana a mana ability takes from the pool as a cost (filter lands, Signets, or one a permanent such as Oppressive Rays taxes), or
## null when it takes none.
func _pool_cost_of(ab: Ability, obj: GameObject = null) -> ManaCost:
	for c in ab.costs:
		var ac := c as AbilityCost
		if ac != null and ac.kind == &"MANA" and str(ac.mana) != "":
			return ManaCost.parse(str(ac.mana)) if obj == null else ability_mana(obj, ab)
	if obj != null and not _ability_cost_changers().is_empty():
		var taxed := ability_mana(obj, ab)
		if not taxed.is_zero():
			return taxed
	return null


func ab_cost_text(ab: Ability) -> String:
	for c in ab.costs:
		var ac := c as AbilityCost
		if ac != null and ac.kind == &"MANA":
			return str(ac.mana)
	return "mana"


var _paying_now := false
## Permanents the spell being cast taps as a cost of its own ("tap four untapped creatures you control"): not for mana as well.
var mana_locked: Array = []
## How often each part of an additional cost is paid by the way of casting being looked at (KeywordRules.open_slots).
var paid_ns: Array = []


func _submit_activate_mana(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if not _paying_now:
		if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY and state.mode != EngineEnums.EngineMode.PAYING_COSTS:
			r.error = "mana ability not legal now"
			return r
		if state.mode == EngineEnums.EngineMode.GIVING_PRIORITY and action.player_id != int(state.awaiting.get("player_id", -1)):
			r.error = "not your priority"
			return r
		if state.mode == EngineEnums.EngineMode.PAYING_COSTS and action.player_id != int(state.awaiting.get("player_id", -1)):
			r.error = "not your payment"
			return r
	var obj: GameObject = state.objects.get(action.object_id)
	if obj == null or not (obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.GRAVEYARD] or is_emblem(obj)) or not _makes_mana_for(obj, action.player_id):
		r.error = "illegal source"
		return r
	## ("you may tap lands you don't control for mana": whoever taps it pays what that costs)
	CostManager.AbilityCosts.acting = action.player_id if taps_foreign(obj, action.player_id) else -1
	r = _activate_mana(action, obj)
	CostManager.AbilityCosts.acting = -1
	return r


## An emblem, or what an effect lets a player do for a while (PreconEffects._ability_object)
func is_emblem(obj: GameObject) -> bool:
	return obj.zone == EngineEnums.ZoneId.COMMAND and state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).emblem_ids.has(obj.object_id)


## Whose mana abilities these are: its controller's (its owner's, away from the battlefield), or with Piracy those of anybody's lands.
func _makes_mana_for(obj: GameObject, pid: int) -> bool:
	return (obj.controller_id if obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.COMMAND] else obj.owner_id) == pid or taps_foreign(obj, pid)


## "Until end of turn, you may tap lands you don't control for mana."
func taps_foreign(obj: GameObject, pid: int) -> bool:
	return not state.pirates.is_empty() and obj.zone == EngineEnums.ZoneId.BATTLEFIELD and obj.controller_id != pid and _is_land(obj) \
		and state.pirates.any(func(row: Dictionary) -> bool: return int(row["pid"]) == pid and int(row["turn"]) == state.turn_number)


func _activate_mana(action: GameAction, obj: GameObject) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if obj.definition == null or not (obj.definition is CardDefinition):
		r.error = "no definition"
		return r
	var ab: Ability = null
	if action.ability_id != &"":
		ab = _ability_on(obj, action.ability_id)
	else:
		for candidate in _active_abilities(obj):
			if candidate is Ability and (candidate as Ability).is_mana():
				ab = candidate
				break
	## ("Exile ~ from your hand: Add {R}.": only from there, and nothing else from there)
	if ab == null or not ab.is_mana() or not works_in(ab, obj.zone) or (taps_foreign(obj, action.player_id) and not ab.has_tap_cost()):
		r.error = "not a mana ability"
		return r
	if activation_locked(obj, true, ab):
		r.error = "can't be activated"
		return r
	## "Activate only as an instant." (Lion's Eye Diamond): not in the middle of casting something.
	if ab.restrictions.has("AS_INSTANT") and (_paying_now or state.mode != EngineEnums.EngineMode.GIVING_PRIORITY):
		r.error = "activate it before you cast something"
		return r
	if summoning_sickness_blocks(obj, ab):
		r.error = "summoning sickness"
		return r
	if not costs.can_pay(obj, ab):
		r.error = "cannot pay"
		return r
	if not _mana_restriction_ok(obj, ab):
		r.error = "restricted mana"
		return r
	## A filter land ("{1}, {T}: Add {B}{R}") spends mana from the pool as part of the ability: tap another land first.
	var filter_cost := _pool_cost_of(ab, obj)
	if filter_cost != null:
		var filter_pool: ManaPool = mana.pool(action.player_id)
		if filter_pool != null and not filter_pool.can_pay(filter_cost) and bool(action.extra.get("auto_pay", false)) and state.mode == EngineEnums.EngineMode.GIVING_PRIORITY and not _paying_now:
			_float(action.player_id, obj, filter_cost)
		if filter_pool == null or not filter_pool.can_pay(filter_cost):
			r.error = "needs %s from another source first" % ab_cost_text(ab)
			return r
		var makes := _produced_mana(obj.object_id, ab.ability_id, false)
		if makes != null:
			filter_pool.keep = ["w", "u", "b", "r", "g"].filter(func(ch: String) -> bool: return int(makes.get(ch)) > 0)
		filter_pool.pay_apart(filter_cost)
		filter_pool.keep = []
	## "Sacrifice a creature: Add {C}{C}." (Ashnod's Altar): the player's pick, if the action carries one.
	var mana_picks: Variant = action.extra.get("cost_picks", {})
	costs.picks = mana_picks if mana_picks is Dictionary else {}
	costs.named = int(action.extra.get("x", -1))
	if not costs.can_pay(obj, ab):
		costs.named = -1
		costs.picks = {}
		r.error = "cannot pay"
		return r
	var maker := mana_maker(obj)
	costs.pay(obj, ab)
	color_wish = action.extra["color"] if action.extra.get("color") is Array else []
	## (what was paid, for "Add X mana ..." and "... for each storage counter removed this way")
	var mana_entry := StackEntry.new()
	mana_entry.source_id = obj.object_id
	mana_entry.controller_id = action.player_id
	mana_entry.ctx = {"x": maxi(0, costs.named), "amount": int(costs.paid.get("n", 0)), "cost": costs.paid}
	costs.picks = {}
	costs.named = -1
	_note_act(obj, ab)
	if _cast_source != 0 and (_payment != null or _act_paying):
		_paid_by.append(obj.object_id)
	var sacrificed := ab.has_sacrifice_cost()
	## (CR 106.12: "tapping a permanent for mana" is using a mana ability of it with {T} in its cost)
	var tap_rules := TapMana.rules_for(self, obj, action.player_id) if ab.has_tap_cost() else []
	var tap_types := {}
	## ("{T}: Put a charge counter on ~. Add X mana of any one color, where X is the number of charge counters on ~.": in that order)
	var first_mana := 0
	while first_mana < ab.effects.size() and (ab.effects[first_mana] as AbilityEffect).kind != &"ADD_MANA":
		first_mana += 1
	_mana_riders(ab, mana_entry, ab.effects.slice(0, first_mana) if first_mana < ab.effects.size() else [])
	for fx in ab.effects:
		if fx is AbilityEffect and not mana_effect_happens(obj, fx):
			continue
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA":
			## "{T}: A player of your choice adds {C}." (somebody else adds it, and chooses the color, before anything else happens)
			var for_seat := int(action.extra.get("mana_seat", action.player_id))
			if str((fx as AbilityEffect).params.get("who", "")) == "MANA_SEAT" and for_seat != action.player_id and for_seat >= 0 and for_seat < state.players.size():
				var gift := AbilityEffect.new()
				gift.kind = &"ADD_MANA"
				gift.params = (fx as AbilityEffect).params.merged({"who": "PID_%d" % for_seat}, true)
				put_synthetic(obj, action.player_id, [gift], {"at_once": true, "back_to": state.awaiting.get("player_id", action.player_id)})
				continue
			var amounts := _mana_amounts(obj, fx as AbilityEffect, mana_entry)
			var mana_text: String = _fill_marks(amounts[0], obj)
			## "{1}, {T}: Each player adds {B}{R}{G}."
			if str((fx as AbilityEffect).params.get("who", "")) == "EACH_PLAYER":
				for other in state.players:
					if other.player_id != action.player_id and not other.lost:
						mana.add(other.player_id, resolve_mana(other.player_id, ManaCost.parse(mana_text)), is_snow(obj), maker)
			var same_n: int = amounts[1]
			if mana_text == "" or same_n <= 0:
				continue
			var produced := resolve_mana(action.player_id, ManaCost.parse(mana_text))
			## "... it produces {B} instead of any other type and amount" / "... twice as much of that mana instead"
			if not tap_rules.is_empty():
				var changed := TapMana.replaced(self, tap_rules, action.player_id, produced, same_n)
				produced = changed[0]
				same_n = changed[1]
				for made in TapMana.types_of(produced):
					tap_types[made] = true
			mana_entry.ctx["mana_made"] = TapMana.types_of(produced)
			mana_entry.ctx["mana_count"] = int(mana_entry.ctx.get("mana_count", 0)) + produced.cmc() * same_n
			## "Spend this mana only to cast creature spells" (CR 106.6): besides being usable only while paying for such a spell, the
			## mana stays marked in the pool, so what is left over can't pay for anything else.
			var spend_spec := _spend_only_of(ab) if not taps_foreign(obj, action.player_id) else _spells_only(_spend_only_of(ab))
			var mpool: ManaPool = mana.pool(action.player_id)
			if not spend_spec.is_empty() and mpool != null:
				mpool.spend_ok = pool_spend_ok
				for _rx in same_n:
					mpool.add_restricted(produced, spend_spec, obj.object_id, maker["kinds"])
			else:
				for _sx in same_n:
					mana.add(action.player_id, produced, is_snow(obj), maker)
			## "Whenever you tap a land for mana, add one mana of any type that land produced" (Mirari's Wake-style doublers).
			if obj.definition is CardDefinition and (obj.definition as CardDefinition).is_land() and _has_land_mana_doubler(action.player_id):
				for sym in ["W", "U", "B", "R", "G", "C"]:
					var have := produced.colorless if sym == "C" else int(produced.get(sym.to_lower()))
					if have > 0:
						mana.add(action.player_id, ManaCost.parse("{%s}" % sym))
						break

		elif fx is AbilityEffect and (fx as AbilityEffect).kind == &"DEAL_DAMAGE":
			## Pain lands: "~ deals 1 damage to you" happens as the mana is made.
			var hurt := apply_prevention(null, action.player_id, int((fx as AbilityEffect).params.get("n", 0)), obj.object_id)
			if hurt > 0:
				RuleWords.hurt(self, action.player_id, hurt)
				state.log.append(EngineEnums.EventType.DAMAGE, action.player_id, {to_player = action.player_id, amount = hurt, object_id = obj.object_id})
			Shields.flush(self)
			if sba != null:
				sba.check(self)
		elif fx is AbilityEffect and (fx as AbilityEffect).kind == &"FREEZE" and bool((fx as AbilityEffect).params.get("self", false)):
			## "~ doesn't untap during your next untap step." (Mogg Hollows): spent by that untap step (TurnManager._untap).
			obj.marks["frozen"] = true
	color_wish = []
	## The rest of what it does ("{1}: Add {B}. If this ability has been activated four or more times this turn, sacrifice ~ ..."): right away,
	## like the mana (CR 605.3b)
	_mana_riders(ab, mana_entry, ab.effects.slice(first_mana) if first_mana < ab.effects.size() else ab.effects)
	## (what a sacrifice cost recorded is for this activation only)
	for sk in ["sac_power", "sac_toughness", "sac_mv", "sac_id"]:
		obj.marks.erase(sk)
	_monarch_land_bonus(action.player_id, obj)
	state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, action.player_id, {
		object_id = obj.object_id,
		ability_id = str(ab.ability_id),
	})
	## "Whenever enchanted land is tapped for mana, its controller adds an additional {G}." (CR 605.1b: right away, no stack)
	if obj.definition is CardDefinition and (obj.definition as CardDefinition).is_land():
		for extra_text in aura_extra_mana(obj):
			mana.add(obj.controller_id, resolve_mana(obj.controller_id, ManaCost.parse(str(extra_text))))
	if not tap_rules.is_empty():
		TapMana.add_bonuses(self, tap_rules, action.player_id, obj, tap_types.keys())
	## "Whenever an opponent taps a land for mana ..." (Manabarbs, Storm Cauldron and the like).
	if triggers != null and ab.has_tap_cost():
		if obj.definition is CardDefinition and Query._matches(obj, obj, {"type": "land"}):
			note_fact(action.player_id, "tapped_land")
		triggers.on_tap_for_mana(self, obj, action.player_id, mana_entry.ctx.get("mana_made", []))
	if triggers != null:
		triggers.on_mana_ability(self, obj, action.player_id, ab, int(mana_entry.ctx.get("mana_count", 0)))
	if sacrificed:
		state.zones.sacrifice(obj.object_id)
	elif _has_cost_kind(ab, &"EXILE_SELF"):
		state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
	CostManager.AbilityCosts.leave(self, obj, ab, null)
	r.ok = true
	return r


func _mana_riders(ab: Ability, entry: StackEntry, effects: Array) -> void:
	var riders := effects.filter(func(rf: Variant) -> bool: return rf is AbilityEffect and not (rf as AbilityEffect).kind in [&"ADD_MANA", &"DEAL_DAMAGE", &"FREEZE"])
	if riders.is_empty():
		return
	entry.kind = StackEntry.Kind.ACTIVATED
	entry.ability_id = ab.ability_id
	entry.effects = riders
	entry.cursor = 0
	entry.ctx["act_key"] = str(ab.ability_id)
	state.resolving += 1
	executor._resolve_once(self, entry)
	state.resolving -= 1


## Whether a mana ability does more than make mana, so that a player may want it for that and picks it from the card's menu ("{2}, {T},
## Sacrifice ~: Add {W}{U}. Draw a card."), or works from the graveyard.
func mana_does_more(ab: Ability) -> bool:
	return ab != null and ab.is_mana() and (ab.restrictions.has("FROM_GRAVEYARD") or ab.effects.any(func(fx: Variant) -> bool:
		return not (fx as AbilityEffect).kind in [&"ADD_MANA", &"DEAL_DAMAGE", &"FREEZE", &"NOTE_UNREAD"] or str((fx as AbilityEffect).params.get("who", "")) == "MANA_SEAT"))


## Whether the player's other sources can make the mana a filter's own cost asks for.
func can_float(player_id: int, filter: GameObject, cost: ManaCost) -> bool:
	var was := mana_locked
	mana_locked = was + [filter.object_id]
	var ok := _can_afford_plain(player_id, cost)
	mana_locked = was
	return ok


## Taps the player's other sources until the pool can pay `cost` (nothing is spent yet).
func _float(player_id: int, filter: GameObject, cost: ManaCost) -> void:
	if not can_float(player_id, filter, cost):
		return
	var was := [_payment, _paying_now, mana_locked]
	_payment = cost
	_paying_now = true
	mana_locked = mana_locked + [filter.object_id]
	var pool: ManaPool = mana.pool(player_id)
	for _i in 24:
		if pool.can_pay(cost):
			break
		var pick := _pick_auto_mana(player_id)
		if pick == null or not _submit_activate_mana(pick).ok:
			break
	_payment = was[0]
	_paying_now = was[1]
	mana_locked = was[2]


func _submit_cast_spell(action: GameAction) -> SubmitResult:
	var obj: GameObject = state.objects.get(action.object_id)
	var theirs := obj != null and obj.controller_id != action.player_id and (can_play_from_exile(action.player_id, obj) or not PlayEffects.allowed(self, action.player_id, obj).is_empty() \
			or (obj.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.LIBRARY] and not KeywordRules.OwnCasts.ZoneCasts.open_for(self, action.player_id, obj).is_empty()) \
			or (obj.zone == EngineEnums.ZoneId.GRAVEYARD and yard_is(action.player_id, obj)))
	if theirs:
		obj.controller_id = action.player_id
	var r := _begin_cast(action)
	if theirs and not r.ok:
		_give_back(obj)
	return r


## A card in exile belongs to its owner again (casting it was called off).
func _give_back(obj: GameObject) -> void:
	if obj != null and obj.zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.LIBRARY]:
		obj.controller_id = obj.owner_id


func _begin_cast(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		r.error = "not in priority"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	var obj: GameObject = state.objects.get(action.object_id)
	if obj == null or obj.controller_id != action.player_id:
		r.error = "illegal spell"
		return r
	x_asked = int(action.extra.get("x", 0))
	var barred := _cast_forbidden(obj)
	x_asked = 0
	if barred:
		r.error = "can't cast it now"
		return r
	var cast_mode := str(action.extra.get("mode", ""))
	var from_exile := obj.zone == EngineEnums.ZoneId.EXILE and (can_play_from_exile(action.player_id, obj) or (cast_mode in KeywordRules.EXILE_MODES and obj.owner_id == action.player_id))
	var from_graveyard := obj.zone == EngineEnums.ZoneId.GRAVEYARD and (cast_mode in KeywordRules.GRAVEYARD_MODES or (cast_mode == "sneak" and kw.sneaks_from_yard(action.player_id, obj)) \
		or (cast_mode in ["", "adventure"] and not PlayEffects.allowed(self, action.player_id, obj).is_empty() \
			and cast_mode == str(PlayEffects.allowed(self, action.player_id, obj).get("as", ""))))
	var from_top := can_play_from_top(action.player_id, obj)
	var own_way := KeywordRules.OwnCasts.allows(self, action.player_id, obj, action.extra)
	if obj.zone != EngineEnums.ZoneId.HAND and obj.zone != EngineEnums.ZoneId.COMMAND and not from_exile and not from_graveyard and not from_top and not own_way:
		r.error = "not in hand or command"
		return r
	if from_exile and obj.controller_id != action.player_id and not can_play_from_exile(action.player_id, obj):
		r.error = "illegal spell"
		return r
	if _is_land(obj):
		r.error = "use PLAY_LAND"
		return r
	if not kw.timing_ok(action.player_id, obj, cast_mode, action.extra):
		r.error = "illegal timing"
		return r
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	_cast_extra = action.extra.duplicate()
	_cast_plan = kw.plan(action.player_id, obj, _cast_extra)
	if not bool(_cast_plan.ok):
		r.error = str(_cast_plan.error)
		return r
	## (Spider Climb: "If you cast it any time a sorcery couldn't have been cast, ... sacrifices it at the beginning of the next
	## cleanup step.")
	_cast_plan["sorcery_time"] = action.player_id == state.active_player_id and _is_main_phase() and _stack_empty()
	## (whatever already triggered goes on the stack before the spell does, CR 603.3b)
	process_zone_events()
	_cast_cover = {}
	_cast_source = obj.object_id
	_cast_base = (state.stack as MagicStack).size()
	_cast_from_command = obj.zone == EngineEnums.ZoneId.COMMAND
	_cast_targets = []
	_cast_queries = []
	## Overload (CR 702.96) and cleave (CR 702.148) change the spell's text: read the changed text now so its
	## targets (none, for overload) are the ones chosen.
	var variant := KeywordRules.variant_def(def, str(_cast_plan.get("mode", cast_mode)))
	if variant != null:
		_cast_plan["variant_def"] = variant
		def = variant
	def = KeywordRules.cast_face(def, str(_cast_plan.get("mode", cast_mode)))
	## "All instances of color words in the text of spells and permanents are changed to the chosen color word." (Swirl the Mists)
	var worded: CardDefinition = AbilityExecutor.DipperEffects.MerlinEffects.swirled(self, def)
	if worded != def:
		_cast_plan["worded_def"] = worded
		def = worded
	var slots := kw.cast_slots(def, _cast_plan)
	if not slots.is_empty() and str(_cast_plan.get("mode", cast_mode)) != "overload":
		_cast_queries = TargetingManager.TargetGroups.open(slots, func(n: Variant) -> int: return amount_now(obj, n), int(_cast_plan.get("kicks", 0)), _cast_plan)
		## ("For each player, choose target ... permanent that player controls": nobody has to have one)
		_cast_queries = _cast_queries.map(func(slot: Variant) -> Variant: return TargetingManager.TargetGroups.where_any(self, slot, obj.object_id))
		## ("as though it had flash if it targets a commander")
		if cast_mode == "flash_if" and (KeywordRules.static_of(def, "flash_if", {}) as Dictionary).has("targets") and not _cast_queries.is_empty():
			_cast_queries = [(_cast_queries[0] as Dictionary).merged({"as_cast": KeywordRules.static_of(def, "flash_if", {})["targets"]}, true)] + _cast_queries.slice(1)
		if not _fill_empty_slots():
			state.mode = EngineEnums.EngineMode.CASTING
			state.awaiting = {player_id = action.player_id, type = &"targets", source_id = obj.object_id}
			state.passed_since_action.clear()
			r.ok = true
			return r
	return _begin_payment(action.player_id, def, action.extra)


func _submit_pay_mana(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.PAYING_COSTS:
		r.error = "not paying"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your payment"
		return r
	if _payment == null:
		r.error = "no remaining cost"
		return r
	var pool: ManaPool = mana.pool(action.player_id)
	if pool != null:
		pool.only = _only_mana_from()
	if pool == null or not pool.can_pay(_payment):
		r.error = "cannot pay"
		return r
	pool.pay(_payment)
	_payment = ManaCost.new()
	r.ok = true
	return r


func _submit_confirm_pay(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.PAYING_COSTS:
		r.error = "not paying"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your payment"
		return r
	if _payment == null or not _payment.is_zero():
		r.error = "cost remaining"
		return r
	if _act_paying:
		return _put_activated_on_stack()
	return _put_spell_on_stack(action.player_id)


func _submit_cancel_cast(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.PAYING_COSTS and state.mode != EngineEnums.EngineMode.CASTING:
		r.error = "not paying"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your payment"
		return r
	## Phyrexian life paid up front comes back when the cast is called off (CR 601.2h is undone with the cast).
	if _cast_life_paid > 0:
		state.players[action.player_id].life += _cast_life_paid
	_cast_life_paid = 0
	_give_back(state.objects.get(_cast_source))
	_cast_source = 0
	_payment = null
	_act_x = 0
	_paid_by = []
	mana_locked = []
	_cast_from_command = false
	_cast_queries = []
	_cast_targets = []
	_cast_plan = {}
	_cast_cover = {}
	_cast_extra = {}
	_act_paying = false
	_act_ability_id = &""
	priority.give(state, action.player_id)
	state.passed_since_action.clear()
	r.ok = true
	return r


func _put_spell_on_stack(player_id: int) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var obj: GameObject = state.objects.get(_cast_source)
	if obj == null:
		r.error = "source gone"
		return r
	var source_id: int = obj.object_id
	var paid_by := _paid_by.duplicate()
	_paid_by = []
	mana_locked = []
	var team: Array = (_cast_plan.get("team_ids", []) as Array).duplicate()
	kw.pay_extras(player_id, _cast_plan, _cast_cover)
	var moved: GameObject = state.zones.move(obj.object_id, EngineEnums.ZoneId.STACK, player_id)
	if moved == null:
		r.error = "stack move failed"
		return r
	for helper in _cast_cover.get("tap_ids", []):
		if state.objects.has(int(helper)):
			(state.objects[int(helper)] as GameObject).marks["convoked_for"] = moved.object_id
	## ("until ~ is cast from exile", Lasting)
	if obj.zone == EngineEnums.ZoneId.EXILE:
		state.cast_from_exile[source_id] = true
		note_fact(player_id, "exile_played")
	kw.mark_cast(moved, _cast_plan)
	if not bool(_cast_plan.get("sorcery_time", true)) and _has_static(moved.definition as CardDefinition if moved.definition is CardDefinition else null, "flash_sac_cleanup"):
		moved.marks["sac_cleanup"] = true
	var entry: StackEntry = (state.stack as MagicStack).push_spell(
		moved, player_id, _cast_targets, state.next_stack_id, source_id
	)
	state.next_stack_id += 1
	entry.ctx = {"kicked": moved.kicked, "mode": moved.cast_mode}
	## (bestow and mutate have their own rules for a target that's gone, CR 702.103e, 702.140b)
	if not (moved.cast_mode in ["bestow", "mutate", "overload"]):
		entry.target_slots = _cast_queries.duplicate()
	_spell_extras(entry, moved, _cast_plan)
	_picks_to_come(entry)
	var def: CardDefinition = moved.definition as CardDefinition if moved.definition is CardDefinition else null
	state.log.append(EngineEnums.EventType.SPELL_CAST, player_id, {
		object_id = moved.object_id,
		stack_id = entry.stack_id,
	})
	if _cast_from_command and def != null:
		var key := def.oracle_id if def.oracle_id != "" else def.name
		var prev := int(state.players[player_id].commander_cast_count.get(key, 0))
		state.players[player_id].commander_cast_count[key] = prev + 1
	_cast_source = 0
	_payment = null
	_cast_from_command = false
	_cast_plan = {}
	_cast_cover = {}
	_cast_extra = {}
	state.passed_since_action.clear()
	_consume_flash_grant(player_id, moved)
	_spend_riders(player_id, moved, paid_by)
	_mark_uncounterable(player_id, moved)
	if triggers != null:
		triggers.on_spell_cast(self, moved, player_id)
		## ("Whenever ~ becomes tapped to pay a teamwork cost")
		if not team.is_empty():
			Events.tell(self, "EV_TEAMED", {"player": player_id, "objs": team.map(func(id: Variant) -> GameObject: return state.objects.get(int(id))).filter(
				func(o: Variant) -> bool: return o != null)})
		triggers.check_crime(self, player_id, entry.targets)
		triggers.on_expend(self, player_id, moved.mana_spent)
	kw.check_ward(entry)
	(state.stack as MagicStack).place_at(entry, _cast_base)
	## (chosen or done as it's cast: "As an additional cost to cast ~, choose a creature type.", a paid sticker kicker, CR 702.33h)
	kw.does_at_once(moved, "CAST_SELF")
	if bool(moved.marks.get("sticker kicked", false)):
		var ticket := AbilityEffect.new()
		ticket.kind = &"TICKETS"
		ticket.params = {"n": 1}
		var stick := AbilityEffect.new()
		stick.kind = &"STICK"
		stick.params = {"kind": "", "on": {"self": true}}
		put_synthetic(moved, player_id, [ticket, stick], {"at_once": true, "back_to": player_id})
	if do_at_once() and state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		r.ok = true
		return r
	if sba != null and sba.check(self):
		r.ok = true
		return r
	state.mode = EngineEnums.EngineMode.GIVING_PRIORITY
	state.priority_player_id = player_id
	state.awaiting = {player_id = player_id, type = &"priority"}
	r.ok = true
	return r


## What a cast choice adds to the spell on the stack: escalate's number of modes, a promised gift on an instant or
## sorcery ("they draw a card before its other effects", CR 702.174b).
func _spell_extras(entry: StackEntry, spell: GameObject, plan: Dictionary) -> void:
	## "If you control a Wizard as you cast this spell, you may choose two instead."
	if def0_spell(spell) != null:
		for mfx in def0_spell(spell).effects:
			var more_if: Variant = (mfx as AbilityEffect).params.get("more_if")
			if more_if is Dictionary and bool((more_if as Dictionary).get("cast", false)):
				entry.ctx["more_modes"] = layers.condition_met(state, spell, more_if["cond"])
			## "If you control a commander as you cast this spell, you may choose both instead."
			if bool((mfx as AbilityEffect).params.get("both_if_commander", false)):
				entry.ctx["had_commander"] = CardEffects._controls_commander(self, spell.controller_id)
		## ("... among creatures you controlled as you cast ~", "if you controlled a Mount as you cast ~": looked at now)
		for cfx in def0_spell(spell).effects:
			AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.as_cast(executor, self, entry, spell, (cfx as AbilityEffect).params)
	if int(plan.get("escalate", 0)) > 0:
		entry.ctx["modes_n"] = 1 + int(plan["escalate"])
	## Overload (CR 702.96): no targets; the effects happen for each object the target could have been.
	if spell.cast_mode == "overload" and def0_spell(spell) != null and not def0_spell(spell).targets.is_empty():
		entry.ctx["overload"] = true
		entry.ctx["ov_spec"] = def0_spell(spell).targets[0]
		entry.targets = []
	## Entwine (CR 702.42): every mode.
	if bool(spell.marks.get("entwined", false)):
		entry.ctx["modes_n"] = 99
	## Spree / tiered (CR 702.172, 702.183): the modes were chosen and paid for as the spell was cast.
	if plan.has("modes"):
		entry.ctx["modes_fixed"] = (plan["modes"] as Array).duplicate()
	## X chosen as it was cast (CR 107.3a).
	if spell.x_paid > 0:
		entry.ctx["x"] = spell.x_paid
	if plan.has("tally_cost"):
		entry.ctx["tally_cost"] = plan["tally_cost"]
	## A creature sacrificed as an additional cost (Fling, Bone Splinters): its power and toughness as it was sacrificed.
	if plan.has("sacrificed_power"):
		entry.ctx["sacrificed"] = (plan.get("sac_ids", []) as Array).size() + (1 if int(plan.get("sac_id", 0)) != 0 else 0)
		entry.ctx["sac_ids"] = (plan.get("sac_ids", []) as Array).duplicate()
		entry.ctx["sacrificed_power"] = int(plan["sacrificed_power"])
		entry.ctx["sacrificed_toughness"] = int(plan.get("sacrificed_toughness", 0))
		entry.ctx["sacrificed_mv"] = int(plan.get("sacrificed_mv", 0))
	var pool: ManaPool = mana.pool(entry.controller_id)
	if pool != null:
		spell.mana_spent = pool.spent_total
		spell.colors_spent = pool.spent_colors.keys()
		## Adamant: "If at least three blue mana was spent to cast this spell" (LayerManager.condition_met "spent_min")
		spell.marks["spent_amounts"] = pool.spent_amounts.duplicate()
		## "If mana from a Treasure was spent to cast it" (ManaPool.came_from)
		if not pool.spent_from.is_empty():
			spell.marks["spent_from"] = pool.spent_from.duplicate(true)
			entry.ctx["spent_from"] = spell.marks["spent_from"]
			var paid_kinds := {}
			for made in pool.spent_from:
				for word in made["kinds"]:
					paid_kinds[str(word)] = true
			for word in paid_kinds:
				note_fact(entry.controller_id, "paid_" + word)
		if not pool.spent_snow.is_empty():
			spell.marks["spent_snow"] = pool.spent_snow.duplicate()
	var def: CardDefinition = spell.definition as CardDefinition if spell.definition is CardDefinition else null
	## Fuse (CR 702.102) and splice onto Arcane (CR 702.47b): the effects of the other half, then of the spliced cards, follow its own.
	if def != null:
		entry.effects.append_array(kw.added_effects(def, plan))
	if spell.gift_promised:
		entry.ctx["gift"] = true
		if def != null and (def.is_instant() or def.is_sorcery()):
			var g := AbilityEffect.new()
			g.kind = &"GIFT"
			g.params = {"kind": str(def.kw().get("gift", "card"))}
			entry.effects.push_front(g)
	## Awaken (CR 702.113a): the spell also has "put N +1/+1 counters on a land you control; it becomes a creature".
	if bool(spell.marks.get("awakening", false)) and def != null and def.kw().has("awaken"):
		var afx := AbilityEffect.new()
		afx.kind = &"AWAKEN"
		afx.params = {"n": int(def.kw().awaken.n)}
		entry.effects.append(afx)
	if def != null and def.kw().has("epic"):
		entry.ctx["epic_ctx"] = entry.ctx.duplicate()
	## Copies made as it is cast: replicate (CR 702.56), conspire (CR 702.78), casualty (CR 702.153).
	var copies := int(spell.marks.get("replicate", 0))
	if bool(spell.marks.get("conspired", false)):
		copies += 1
	if bool(spell.marks.get("casualty", false)):
		copies += 1
	for i in copies:
		var twin := PreconEffects.copy_spell(self, entry, entry.controller_id)
		## ("The copy isn't legendary and has starting loyalty X.")
		if twin != null and spell.marks.has("casualty_power") and twin.ctx.get("copy_def") is CardDefinition:
			var changed: CardDefinition = (twin.ctx["copy_def"] as CardDefinition).copy_def()
			ZoneManager.apply_copy_exceptions(changed, {"not_legendary": true, "loyalty": int(spell.marks["casualty_power"])})
			twin.ctx["copy_def"] = changed


func def0_spell(spell: GameObject) -> Ability:
	var d: CardDefinition = spell.definition as CardDefinition if spell != null and spell.definition is CardDefinition else null
	return d.spell_ability() if d != null else null



## Casts a card without paying its mana cost ("play the exiled card without paying its mana cost"): picks
## targets automatically, moves it to the stack and runs cast triggers. False if it has no legal target.
func cast_free(player_id: int, object_id: int, extra: Dictionary = {}) -> bool:
	return kw.cast_now(player_id, object_id, extra, true)


func _legal_paying(player_id: int) -> Array:
	var out: Array = []
	if int(state.awaiting.get("player_id", -1)) != player_id:
		return out
	out.append_array(_legal_mana_abilities(player_id))
	if _payment != null and not _payment.is_zero():
		var pool: ManaPool = mana.pool(player_id)
		if pool != null and pool.can_pay(_payment):
			var pay := GameAction.new()
			pay.kind = GameAction.Kind.PAY_MANA
			pay.player_id = player_id
			out.append(pay)
	if _payment == null or _payment.is_zero():
		var conf := GameAction.new()
		conf.kind = GameAction.Kind.CONFIRM_PAY
		conf.player_id = player_id
		out.append(conf)
	var cancel := GameAction.new()
	cancel.kind = GameAction.Kind.CANCEL_CAST
	cancel.player_id = player_id
	out.append(cancel)
	return out


## The object a payment in progress (or a "can I afford it" question) is for, and whether it is an ability.
func _pay_ctx_object() -> GameObject:
	if _cast_source != 0 and (_payment != null or _act_paying):
		return state.objects.get(_cast_source)
	return _afford_ctx


func _pay_ctx_is_ability() -> bool:
	if _cast_source != 0 and (_payment != null or _act_paying):
		return _act_paying
	return _afford_is_ability


## Whether `pid` has the mana for this ability, counting mana that may only be spent on abilities like it (CR 106.6).
func can_afford_ability(pid: int, obj: GameObject, ab: Ability, cost: ManaCost) -> bool:
	var saved := _afford_ctx
	var saved_kind := _afford_is_ability
	_afford_ctx = obj
	_afford_is_ability = true
	_afford_ab = ab
	var ok := can_afford(pid, cost)
	if not ok and cost.hybrid.is_empty():
		for way in [&"WATERBEND", &"CREATURES"]:
			var n := costs.waterbend_amount(ab, way)
			ok = ok or (n > 0 and kw.cover_waterbend(pid, obj, cost, n, way == &"CREATURES", true) != cost)
	_afford_ctx = saved
	_afford_is_ability = saved_kind
	_afford_ab = null
	return ok


static var _only_texts := {}


## While paying for (or asking if you can afford) a spell that may only be paid with mana from some sources: "Spend only mana produced by creatures
## to cast this spell." (Myr Superion) -> ["creature"], "... by basic lands ..." (Imperiosaur) -> ["basic"]; [] = any mana.
func _only_mana_from() -> Array:
	var target := _pay_ctx_object()
	if target == null or _pay_ctx_is_ability() or not (target.definition is CardDefinition):
		return []
	## "Spend only mana produced by Treasures to cast it this way.": the way it's cast (KeywordRules.plan)
	if target.marks.has("only_from"):
		return target.marks["only_from"]
	var text := (target.definition as CardDefinition).oracle_text
	if not _only_texts.has(text):
		var low := text.to_lower()
		_only_texts[text] = ["creature"] if low.contains("spend only mana produced by creatures to cast") else (["basic"] if low.contains("spend only mana produced by basic lands to cast") else [])
	return _only_texts[text]


## Conditions printed on a mana ability: "Activate only if you control five or more lands" ({min_lands}) and
## "Spend this mana only to cast ..." ({spend_only}). Strings in `restrictions` are timing rules, checked elsewhere.
func _mana_restriction_ok(obj: GameObject, ab: Ability) -> bool:
	## "Spend only mana produced by creatures to cast this spell" (Myr Superion): only creatures may pay for it.
	var only_from := _only_mana_from()
	if not only_from.is_empty() and not (mana_maker(obj)["kinds"] as Array).any(func(k: Variant) -> bool: return only_from.has(k)):
		return false
	for r in ab.restrictions:
		if not (r is Dictionary):
			continue
		var d: Dictionary = r
		if d.has("min_lands") and Query.count_objects(state, obj, {"controller": "SOURCE_CONTROLLER", "type": "land"}) < int(d.min_lands):
			return false
		## "Activate only if you control five or more lands" read as a general condition (Temple of the False God).
		if d.has("cond") and not layers.condition_met(state, obj, d["cond"] as Dictionary):
			return false
		## (one that costs a card is used by hand, before the spell it's for is cast: its mana waits in the pool, marked for that use)
		if d.has("spend_only") and not _spend_spec_ok(d.spend_only as Dictionary, obj) and not _consumes_cards(obj.object_id, ab.ability_id):
			return false
	return act_limit(obj, ab, obj.controller_id) == ""


## Why an activated ability can't be activated once more, "" when it can: "Activate only once each turn", "no more than three times each
## turn" (CR 602.5b), "Activate only once.", exhaust (CR 702.177a) and power-up (CR 702.193a), "only during your turn", "only as a sorcery".
func act_limit(obj: GameObject, ab: Ability, actor: int) -> String:
	return _act_limit(obj, ab, actor)


## "You may activate equip abilities any time you could cast an instant." (Leonin Shikari), "As long as ~ entered this turn, you may activate her
## loyalty abilities any time you could cast an instant." Static `fast_acts`: EQUIP, LOYALTY (of planeswalkers you control), OWN_LOYALTY.
func acts_fast(obj: GameObject, ab: Ability, actor: int) -> bool:
	var equips := ab.restrictions.has("SORCERY_SPEED") and not ab.effects.is_empty() and str((ab.effects[0] as AbilityEffect).kind) == "ATTACH" \
		and obj.definition is CardDefinition and (obj.definition as CardDefinition).type_line.contains("Equipment")
	var loyal := ab.restrictions.has("LOYALTY")
	if not equips and not loyal:
		return false
	return RuleWords.standing(state, "fast_acts").any(func(p: Array) -> bool:
		var src: GameObject = p[0]
		## ("loyalty abilities of Jace planeswalkers you control")
		if p[1].has("query") and not Query._matches(obj, src, p[1]["query"]):
			return false
		match str(p[1]["fast_acts"]):
			"EQUIP":
				return equips and src.controller_id == actor
			"LOYALTY":
				return loyal and src.controller_id == actor
			"OWN_LOYALTY":
				return loyal and src.object_id == obj.object_id
		return false)


func _act_limit(obj: GameObject, ab: Ability, actor: int) -> String:
	if ab.restrictions.is_empty():
		return ""
	var id := str(ab.ability_id)
	if ab.restrictions.has("SORCERY_SPEED") and (actor != state.active_player_id or not _is_main_phase() or not _stack_empty() or _payment != null) and not acts_fast(obj, ab, actor):
		return "NOT_SORCERY_SPEED"
	if ab.restrictions.has("MY_TURN") and actor != state.active_player_id:
		return "NOT_YOUR_TURN"
	if ab.restrictions.has("POWER_UP") and int(state.turn_marks.get("no_power_up", -1)) == state.turn_number:
		return "NOT_THIS_TURN"
	if int(obj.marks.get("exhausted_" + id, 0)) > 0:
		if ab.restrictions.has("EXHAUST") and not _exhausts_again(actor):
			return "EXHAUSTED"
		if ab.restrictions.has("POWER_UP"):
			if int(obj.marks["exhausted_" + id]) >= 1 + _more_acts(obj, "power-up"):
				return "POWERED_UP"
		if ab.restrictions.has("ONLY_ONCE"):
			return "ONLY_ONCE"
	var most := 1 if ab.restrictions.has("ONCE_EACH_TURN") else (2 if ab.restrictions.has("TWICE_EACH_TURN") else -1)
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).has("times_each_turn"):
			most = amount_now(obj, r["times_each_turn"])
	if most >= 0 and acts_this_turn(obj, id) >= most:
		return "ALREADY_ACTIVATED" if most == 1 else "NO_MORE_THIS_TURN"
	if x_set_by(obj, ab) > maxi(0, _max_x_by_mana(actor, obj, ab)):
		return "NOT_ENOUGH_MANA"
	return ""


## "Each power-up ability of permanents you control can be activated an additional time.", "Creatures you control can boast twice during each of
## your turns rather than once.": how many times more than the once it says.
func _more_acts(obj: GameObject, word: String) -> int:
	var more := 0
	for pair in RuleWords.standing(state, "more_acts"):
		var rule: Dictionary = pair[1]["more_acts"]
		if str(rule["word"]) != word or not Query._matches(obj, pair[0], rule["of"]):
			continue
		if bool(rule.get("twice", false)):
			if state.active_player_id == (pair[0] as GameObject).controller_id:
				more = maxi(more, 1)
		else:
			more += 1
	return more


## How often this ability of the permanent was activated this turn.
func acts_this_turn(obj: GameObject, ability_id: String) -> int:
	return int(obj.marks.get("act_count_" + ability_id, 0)) if obj != null and int(obj.marks.get("act_turn_" + ability_id, -1)) == state.turn_number else 0


## "During your turn, as long as you haven't activated an exhaust ability this turn, you may activate exhaust abilities as though they haven't been
## activated." (Elvish Refueler)
func _exhausts_again(pid: int) -> bool:
	return pid == state.active_player_id and not state.players[pid].turn_facts.has("exhausts") \
		and RuleWords.standing(state, "exhaust_again").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid)


func _note_act(obj: GameObject, ab: Ability) -> void:
	var id := str(ab.ability_id)
	if ab.restrictions.has("EXHAUST"):
		note_fact(obj.controller_id, "exhausts")
	if ab.restrictions.has("EXHAUST") or ab.restrictions.has("POWER_UP") or ab.restrictions.has("ONLY_ONCE"):
		obj.marks["exhausted_" + id] = int(obj.marks.get("exhausted_" + id, 0)) + 1
	if ability_word(ab) == "equip":
		note_fact(obj.controller_id, "equips")
	if ab.restrictions.has("POWER_UP"):
		note_fact(obj.controller_id, "power_ups")
	## ("the first activated ability you activate during your turn that targets a creature you control")
	if not ab.is_mana() and _cast_targets.any(func(t: Variant) -> bool: return state.objects.has(int(t)) and (state.objects[int(t)] as GameObject).zone == EngineEnums.ZoneId.BATTLEFIELD \
			and (state.objects[int(t)] as GameObject).controller_id == obj.controller_id and is_creature_now(state.objects[int(t)])):
		note_fact(obj.controller_id, "own_aims")
	if Query._matches(obj, obj, {"type": "artifact"}):
		note_fact(obj.controller_id, "artifact_acts")
	if ab.restrictions.is_empty() and not ab.text.contains("has been activated"):
		return
	obj.marks["act_count_" + id] = acts_this_turn(obj, id) + 1
	obj.marks["act_turn_" + id] = state.turn_number


## Whether mana under a "Spend this mana only to ..." restriction (CR 106.6) may pay for the spell or ability being paid for (or
## asked about) now. `src` is the mana's source, for specs that refer to it ("of the chosen type").
## The special action being paid for, when restricted mana can be meant for it: "unlock" (a door) or "turn_up" (a permanent).
var _pay_act: String = ""


func can_afford_act(pid: int, cost: ManaCost, act: String) -> bool:
	_pay_act = act
	var ok := can_afford(pid, cost)
	_pay_act = ""
	return ok


func pay_act(pid: int, cost: ManaCost, act: String) -> bool:
	_pay_act = act
	var ok := pay_now(pid, cost)
	_pay_act = ""
	return ok


func _spend_spec_ok(spec: Dictionary, src: GameObject) -> bool:
	## (mana that pays for anything, but does something for the spell it's spent on: Boseiju, Who Shelters All)
	if bool(spec.get("any_use", false)):
		return true
	if spec.has("uses"):
		var what := _pay_ctx_object()
		var ab: Ability = _afford_ab
		if _cast_source != 0 and (_payment != null or _act_paying):
			ab = _ability_on(what, _act_ability_id) if what != null and _act_paying else null
		var extra := _cast_extra if _cast_source != 0 and _payment != null else _afford_extra
		return (spec["uses"] as Array).any(func(use: Dictionary) -> bool: return _use_fits(use, what, _pay_ctx_is_ability(), ab, extra, src))
	if _pay_act != "":
		return (spec.get("acts", []) as Array).has(_pay_act)
	var target := _pay_ctx_object()
	if target == null:
		return false
	if _pay_ctx_is_ability() and not bool(spec.get("abilities", false)):
		return false
	## ("Spend this mana only to activate abilities": no spells at all)
	if not _pay_ctx_is_ability() and bool(spec.get("no_spells", false)):
		return false
	## ("This mana can't be spent to cast spells from your hand.")
	if bool(spec.get("not_from_hand", false)) and not _pay_ctx_is_ability() \
			and (target.zone if target.zone != EngineEnums.ZoneId.STACK else target.cast_from) == EngineEnums.ZoneId.HAND:
		return false
	## (an ability's source can have its own condition: "... or activate an ability" = any source)
	var q: Dictionary = spec.get("ability_query", spec.get("query", {})) if _pay_ctx_is_ability() else spec.get("query", {})
	return Query._matches(target, src if src != null else target, q)


## A mana ability's "Spend this mana only to ..." spec ({} when it has none).
## The same rule for spending mana, and no abilities ("Spend this mana only to cast spells", Piracy).
func _spells_only(spec: Dictionary) -> Dictionary:
	if spec.has("uses"):
		return {"uses": (spec["uses"] as Array).filter(func(use: Dictionary) -> bool: return use.has("cast"))}
	var own := {} if bool(spec.get("any_use", false)) else spec
	return own.merged({"abilities": false}, true)


func _spend_only_of(ab: Ability) -> Dictionary:
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).get("spend_only") is Dictionary:
			return (r as Dictionary).spend_only as Dictionary
	return {}


## ManaPool.spend_ok: restricted mana in a pool (added by a spell or a triggered / loyalty ability).
## Whether one of the things a mana may be spent on (ManaWords: spec.uses) is what's being paid for: `what` the spell, or the source of the
## ability `ab`; `extra` how the spell is cast. `src` made the mana ("of the chosen type").
func _use_fits(use: Dictionary, what: GameObject, is_ability: bool, ab: Ability, extra: Dictionary, src: GameObject) -> bool:
	if use.has("act") or _pay_act != "":
		return _pay_act != "" and str(use.get("act", "")) == _pay_act
	if what == null or not (what.definition is CardDefinition):
		return false
	var def := what.definition as CardDefinition
	var seen: GameObject = src if src != null else what
	if use.has("cost_has"):
		var symbol := "{%s}" % str(use["cost_has"])
		if not is_ability:
			return def.mana_cost.contains(symbol)
		return ab != null and ab.costs.any(func(c: Variant) -> bool: return c is AbilityCost and str((c as AbilityCost).mana).contains(symbol))
	if is_ability:
		if not use.has("ability"):
			return false
		match str(use.get("kw", "")):
			"equip":
				if ab == null or not ab.text.to_lower().begins_with("equip"):
					return false
			"power-up":
				if ab == null or not ab.restrictions.has("POWER_UP"):
					return false
			"class level":
				if ab == null or not str(ab.restrictions).contains("class_level_is"):
					return false
		return Query._matches(what, seen, use["ability"])
	if not use.has("cast"):
		return false
	var from := what.zone if what.zone != EngineEnums.ZoneId.STACK else what.cast_from
	match str(use.get("from", "")):
		"GRAVEYARD":
			if from != EngineEnums.ZoneId.GRAVEYARD:
				return false
		"EXILE":
			if from != EngineEnums.ZoneId.EXILE:
				return false
		"NOT_HAND":
			if from == EngineEnums.ZoneId.HAND:
				return false
	if bool(use.get("not_own", false)) and what.owner_id == (src.controller_id if src != null else what.controller_id):
		return false
	if use.has("has_kw") and not kw.kw_of(what).has(str(use["has_kw"])) and not Array(def.keywords).any(func(k: Variant) -> bool: return str(k).to_lower() == str(use["has_kw"])):
		return false
	if use.has("mode") and str(extra.get("mode", what.cast_mode)) != str(use["mode"]):
		return false
	if bool(use.get("no_x", false)) and def.mana_cost.contains("{X}"):
		return false
	var q: Dictionary = (use["cast"] as Dictionary).duplicate()
	## (how it's being cast is known before it's a spell)
	if q.has("kicked"):
		q.erase("kicked")
		if int(extra.get("kicks", 0)) <= 0 and not what.kicked:
			return false
	if q.has("face_down"):
		q.erase("face_down")
		return str(extra.get("mode", "")) in ["morph", "disguise", "megamorph"] or what.face_down
	return Query._matches(what, seen, q)


## How the spell asked about is meant to be cast, while a cast is only being worked out (KeywordRules.plan).
var _afford_extra: Dictionary = {}


func pool_spend_ok(entry: Dictionary) -> bool:
	return _spend_spec_ok(entry.get("spec", {}) as Dictionary, state.objects.get(int(entry.get("src", 0))))


## `from_lands`: a filter's own cost ("{1}, {T}: Add {B}{R}.") may still have to come from other sources (extra.auto_pay taps them); otherwise
## only what is in the pool pays for it.
func _legal_mana_abilities(player_id: int, from_lands: bool = false) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	## While paying an ability whose cost includes {T}, that permanent can't also tap for the mana (Mosswort Bridge's
	## "{G}, {T}": it must not tap itself for its own {G}, or the {T} can no longer be paid).
	var own_tap_source := 0
	if _act_paying and _cast_source != 0:
		var pay_src: GameObject = state.objects.get(_cast_source)
		var pay_ab: Ability = _ability_on(pay_src, _act_ability_id) if pay_src != null else null
		if pay_ab != null and pay_ab.uses_tap_symbol_cost():
			own_tap_source = _cast_source
	## (Cursed Totem, Stony Silence, Arrest ...: those can't pay for anything)
	var locks := layers != null and layers.locks_around(state)
	## (and the cards in hand and graveyard: "Exile ~ from your hand: Add {R}.", "{1}, Exile ~ from your graveyard: Add one mana of any color.")
	for oid in bf.object_ids + state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id).object_ids + state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, player_id).object_ids + bf.emblem_ids:
		var obj: GameObject = state.objects.get(oid)
		if obj == null or not _makes_mana_for(obj, player_id):
			continue
		var foreign := taps_foreign(obj, player_id)
		if foreign and not _spend_spec_ok({"abilities": false}, null):
			continue
		if obj.zone in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.GRAVEYARD] and (_cast_source == obj.object_id or not (obj.definition is CardDefinition) \
				or not (obj.definition as CardDefinition).oracle_text.contains("from your hand: Add" if obj.zone == EngineEnums.ZoneId.HAND else "from your graveyard: Add")):
			continue
		if (own_tap_source != 0 and int(oid) == own_tap_source) or mana_locked.has(int(oid)):
			continue
		if obj.definition == null or not (obj.definition is CardDefinition):
			continue
		for a in _active_abilities(obj):
			var ab := a as Ability
			if ab == null or not ab.is_mana() or not works_in(ab, obj.zone):
				continue
			if ab.restrictions.has("AS_INSTANT") and (_paying_now or state.mode != EngineEnums.EngineMode.GIVING_PRIORITY):
				continue
			if summoning_sickness_blocks(obj, ab) or (foreign and not ab.has_tap_cost()) or (locks and activation_locked(obj, true, ab)):
				continue
			CostManager.AbilityCosts.acting = player_id if foreign else -1
			var payable := costs.can_pay(obj, ab)
			CostManager.AbilityCosts.acting = -1
			if not payable:
				continue
			if not _mana_restriction_ok(obj, ab):
				continue
			if not _mana_text_makes_mana(obj, ab):
				continue
			var pool_cost := _pool_cost_of(ab, obj)
			if pool_cost != null:
				var lp: ManaPool = mana.pool(player_id)
				if (lp == null or not lp.can_pay(pool_cost)) and not (from_lands and can_float(player_id, obj, pool_cost)):
					continue
			var act := GameAction.new()
			act.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
			act.player_id = player_id
			act.object_id = obj.object_id
			act.ability_id = ab.ability_id
			out.append(act)
	return out


func _can_play_land(player_id: int) -> bool:
	if player_id != state.active_player_id:
		return false
	if not _is_main_phase():
		return false
	if not _stack_empty():
		return false
	return can_play_land_now(player_id)


## Whether a land drop is still available this turn, ignoring timing.
func can_play_land_now(player_id: int) -> bool:
	if not bool(state.land_played.get(player_id, false)):
		return true
	## `land_played` is set once the normal drop is used; an extra-drop permanent can reopen it (CR 305.2a).
	var used := land_drops_used(player_id)
	return used > 0 and used < 1 + extra_land_drops(player_id)


## Land drops taken this turn (CR 305.2). Keyed by turn number so it resets by itself.
func land_drops_used(player_id: int) -> int:
	var rec: Dictionary = state.land_drops.get(player_id, {})
	return int(rec.get("n", 0)) if int(rec.get("turn", -1)) == state.turn_number else 0


## Records a land played as a land drop; `land_played` means "no drops left this turn".
func note_land_played(player_id: int) -> void:
	state.land_drops[player_id] = {"turn": state.turn_number, "n": land_drops_used(player_id) + 1}
	state.land_played[player_id] = land_drops_used(player_id) >= 1 + extra_land_drops(player_id)


## "You may play an additional land on each of your turns." (CR 305.2a)
func extra_land_drops(player_id: int) -> int:
	var n := 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or o.face_down or o.phased_out:
			continue
		## (its condition too: "As long as you control another Elf, you may ...", a Class's level, a station band)
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("extra_land") and layers != null \
					and (o.controller_id == player_id or str(ab.static_spec.get("extra_land_who", "YOU")) == "EACH") \
					and layers.condition_met(state, o, ab.static_spec.get("condition", {})):
				n += int(ab.static_spec["extra_land"])
	## ("Nog gains 'You may play an additional land on each of your turns.'")
	if layers != null:
		for pair in layers.handed_statics(state):
			var lent: Ability = pair[1]
			if lent.speaks(pair[0], "extra_land") and ((pair[0] as GameObject).controller_id == player_id or str(lent.static_spec.get("extra_land_who", "YOU")) == "EACH"):
				n += int(lent.static_spec["extra_land"])
	var once: Dictionary = state.extra_land_once.get(player_id, {})
	if int(once.get("turn", -1)) == state.turn_number:
		n += int(once.get("n", 0))
	return n


## Path of Ancestry: "When that mana is spent to cast a creature spell that shares a creature type with your
## commander, scry 1." The mana ability carries {on_spend: {query, scry}} in its restrictions.
func _spend_riders(player_id: int, spell: GameObject, paid_by: Array) -> void:
	var done := {}
	for sid in paid_by:
		var src: GameObject = state.objects.get(int(sid))
		if src == null or done.has(src.object_id) or not (src.definition is CardDefinition):
			continue
		done[src.object_id] = true
		for a in (src.definition as CardDefinition).mana_abilities():
			for r in (a as Ability).restrictions:
				if not (r is Dictionary) or not (r as Dictionary).has("on_spend"):
					continue
				var rule: Dictionary = (r as Dictionary).on_spend
				var q: Dictionary = rule.get("query", {})
				if not Query._matches(spell, src, q):
					continue
				if bool(q.get("shares_type_with_commander", false)) and not shares_type_with_commander(player_id, spell):
					continue
				var fx := AbilityEffect.new()
				fx.kind = &"SCRY"
				fx.params = {"n": int(rule.get("scry", 1))}
				put_synthetic(src, player_id, [fx], {})


## Whether `spell` shares a creature type with one of the player's commanders (CR 205.3m).
func shares_type_with_commander(player_id: int, spell: GameObject) -> bool:
	if not (spell.definition is CardDefinition):
		return false
	var mine := Query._subtype_words((spell.definition as CardDefinition).type_line)
	for cid in state.players[player_id].commander_ids:
		var c: GameObject = state.objects.get(cid)
		if c == null or not (c.definition is CardDefinition):
			continue
		for t in Query._subtype_words((c.definition as CardDefinition).type_line):
			if mine.has(t):
				return true
	return false


## "The next spell of the chosen type you cast this turn can be cast as though it had flash" (Progenitor's Icon).
func _flash_granted(player_id: int, obj: GameObject) -> bool:
	## "You may cast green creature spells as though they had flash." (Yeva, Shimmer Myr)
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.sources():
			var src: GameObject = state.objects.get(oid)
			if src == null or src.face_down or not (src.definition is CardDefinition):
				continue
			for a in (src.definition as CardDefinition).abilities:
				var ab := a as Ability
				if ab != null and ab.kind == &"STATIC" and ab.static_spec.get("flash_for") is Dictionary and Query._matches(obj, src, ab.static_spec["flash_for"]) \
						and (src.controller_id == player_id or bool(ab.static_spec.get("flash_anyone", false))) \
						and not (bool(ab.static_spec.get("flash_first", false)) and state.players[player_id].spells_cast.any(func(was: GameObject) -> bool:
							return Query._matches(was, src, ab.static_spec["flash_for"]))) \
						and (layers == null or layers.condition_met(state, src, ab.static_spec.get("condition", {}))):
					return true
	for g in state.flash_grants:
		if _flash_grant_fits(g, player_id, obj):
			return true
	return false


## A permission of FLASH_NOW ({pid, q, turn, until, once}) or of Progenitor's Icon ({pid, subtype, turn}) for this card.
func _flash_grant_fits(g: Dictionary, player_id: int, card: GameObject) -> bool:
	if int(g.pid) != player_id:
		return false
	if int(g.turn) != state.turn_number and (str(g.get("until", "EOT")) != "YOUR_NEXT_TURN" or state.active_player_id == player_id):
		return false
	return Query._matches(card, null, g["q"] if g.has("q") else {"type": "creature", "subtype": str(g.subtype)})


## "The next ... spell you cast this turn": a permission for one spell is used up by the first one that fits.
func _consume_flash_grant(player_id: int, spell: GameObject) -> void:
	for i in range(state.flash_grants.size() - 1, -1, -1):
		var g: Dictionary = state.flash_grants[i]
		if bool(g.get("once", g.has("subtype"))) and _flash_grant_fits(g, player_id, spell):
			state.flash_grants.remove_at(i)


func _timing_ok_to_cast(player_id: int, obj: GameObject) -> bool:
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	if only_sorcery_times(player_id) and (player_id != state.active_player_id or not _is_main_phase() or not _stack_empty()):
		return false
	## CR 702.8: flash lets a permanent spell be cast any time you could cast an instant.
	if def != null and (def.is_instant() or _def_has_keyword(def, "flash")):
		return true
	## "You may cast ~ as though it had flash. If you cast it any time a sorcery couldn't have been cast, ..." (Spider Climb)
	if _has_static(def, "flash_sac_cleanup"):
		return true
	## "~ has flash as long as you control a Desert.", "You may cast ~ as though it had flash if ..."
	if def != null and def.abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).kind == &"STATIC" and (a as Ability).static_spec.has("self_flash") \
			and layers.condition_met(state, obj, (a as Ability).static_spec.get("condition", {}))):
		return true
	if _flash_granted(player_id, obj):
		return true
	if player_id != state.active_player_id:
		return false
	if not _is_main_phase():
		return false
	return _stack_empty()


## A static ability of the card with `key` in its spec.
func _has_static(def: CardDefinition, key: String) -> bool:
	if def == null:
		return false
	for a in def.abilities:
		if a is Ability and (a as Ability).kind == &"STATIC" and not (a as Ability).unparsed and (a as Ability).static_spec.has(key):
			return true
	return false


func _def_has_keyword(def: CardDefinition, keyword: String) -> bool:
	for kw in def.keywords:
		if str(kw).to_lower() == keyword:
			return true
	return false


func _is_main_phase() -> bool:
	return state.phase == EngineEnums.Phase.MAIN_1 or state.phase == EngineEnums.Phase.MAIN_2


func _stack_empty() -> bool:
	if state.stack == null:
		return true
	if state.stack is MagicStack:
		return (state.stack as MagicStack).is_empty()
	return true


func _submit_choose_replacement(action: GameAction) -> SubmitResult:
	if state.replacement == null:
		var r := SubmitResult.new()
		r.ok = false
		r.error = "illegal replacement"
		return r
	return state.replacement.submit(self, action)


func _legal_choose_replacement(player_id: int) -> Array:
	if state.replacement == null:
		return []
	return state.replacement.legal_actions(state, player_id)


func _submit_choose_sba(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if sba == null or not sba.apply_choose(self, action.player_id, action.object_id):
		r.error = "illegal sba choice"
		return r
	r.ok = true
	return r


func _legal_choose_sba(player_id: int) -> Array:
	var out: Array = []
	if int(state.awaiting.get("player_id", -1)) != player_id:
		return out
	var ids: Array = state.awaiting.get("object_ids", [])
	for oid in ids:
		var a := GameAction.new()
		a.kind = GameAction.Kind.CHOOSE_SBA
		a.player_id = player_id
		a.object_id = int(oid)
		out.append(a)
	return out


func _begin_payment(player_id: int, def: CardDefinition, extra: Dictionary) -> SubmitResult:
	var r := SubmitResult.new()
	var spell_obj: GameObject = state.objects.get(_cast_source)
	if _cast_plan.is_empty() and spell_obj != null:
		_cast_plan = kw.plan(player_id, spell_obj, _cast_extra)
	## "~ costs {2} less to cast if it targets a tapped creature" (CR 601.2f): the cost is planned again now that the targets are
	## chosen (the plan made as casting began didn't know them).
	elif spell_obj != null and not _cast_targets.is_empty() and ((_cast_plan.get("own_cast", {}) as Dictionary).has("dearer") or _has_target_discount(spell_obj) or _strive_cost(spell_obj) != "" or _battlefield_text_has("that target ")):
		_cast_plan = kw.plan(player_id, spell_obj, _cast_extra)
	var spent_pool: ManaPool = mana.pool(player_id)
	if spent_pool != null:
		spent_pool.reset_spent()
		spent_pool.wanted = _mana_asked(player_id)
	mana_locked = (_cast_plan.get("tap_ids", []) as Array).duplicate()
	_payment = (_cast_plan.cost as ManaCost).duplicate_cost() if _cast_plan.has("cost") else ManaCost.for_card(def.mana_cost if def else "", int(def.cmc) if def else 0)
	## Hybrid and Phyrexian symbols become plain pips now (CR 107.4e, 107.4f); Phyrexian life is paid up front.
	var life_to_pay := 0
	if not _payment.hybrid.is_empty():
		var chosen := resolve_hybrid(player_id, _payment)
		## (no mana may be spent on it: the way that creatures and cards can pay for)
		if KeywordRules.takes_no_mana(spell_obj):
			for way in hybrid_variants(_payment):
				if bool(kw.cover(player_id, spell_obj, way.cost).ok):
					chosen = way
					break
		_payment = chosen.cost
		life_to_pay = int(chosen.life)
	## Convoke and delve cover what the mana sources can't (CR 702.51, 702.66).
	_cast_cover = {}
	if spell_obj != null and (not _can_afford_plain(player_id, _payment) or KeywordRules.takes_no_mana(spell_obj)):
		var cv: Dictionary = kw.cover(player_id, spell_obj, _payment)
		if bool(cv.ok):
			_cast_cover = cv
			_payment = cv.cost
	_cast_life_paid = life_to_pay
	if spell_obj != null:
		spell_obj.marks["phyrexian_life"] = life_to_pay
	pay_life(player_id, life_to_pay)
	state.mode = EngineEnums.EngineMode.PAYING_COSTS
	state.awaiting = {player_id = player_id, type = &"pay", source_id = _cast_source}
	state.passed_since_action.clear()
	if bool(extra.get("auto_pay", false)) and _auto_finish_payment(player_id):
		return _put_spell_on_stack(player_id)
	r.ok = true
	return r


func _submit_choose_targets(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.CASTING:
		r.error = "not targeting"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your choice"
		return r
	if _cast_queries.is_empty() or action.targets.is_empty():
		r.error = "no target"
		return r
	## Targets are chosen one slot at a time; a choice that doesn't fill the last slot waits for the next.
	var chosen: Array = _cast_targets.duplicate()
	for raw in action.targets:
		var slot := chosen.size()
		if slot >= _cast_queries.size():
			break
		var q: Dictionary = _cast_queries[slot] if _cast_queries[slot] is Dictionary else {}
		var tid := int(raw)
		if tid == TargetingManager.NO_TARGET and bool(q.get("optional", false)):
			## "Up to three target creatures": stopping leaves the rest of the same group empty too.
			for k in range(slot, _cast_queries.size()):
				if k > slot and not _same_slot_group(q, _cast_queries[k]):
					break
				chosen.append(TargetingManager.NO_TARGET)
			continue
		if TargetingManager.taken(q, chosen, tid) or targeting == null or not targeting.is_legal(self, q, tid, _cast_source) or not TargetingManager.fits_with(self, q, chosen, tid):
			r.error = "illegal target"
			return r
		if not flag_first(action.player_id, [tid], chosen, _cast_queries.slice(slot + 1), _cast_source, q).has(tid):
			r.error = "a Flagbearer has to be targeted"
			return r
		var so_far := _cast_targets
		_cast_targets = chosen
		var dear := _aim_too_dear(tid)
		_cast_targets = so_far
		if dear:
			r.error = "you couldn't pay for that target"
			return r
		chosen.append(tid)
		## "Any number of target creatures": another slot of the same kind opens after each choice.
		if bool(q.get("any_number", false)):
			var again := q.duplicate()
			again["optional"] = true
			_cast_queries.insert(slot + 1, again)
	_cast_targets = chosen
	if not _fill_empty_slots():
		state.passed_since_action.clear()
		r.ok = true
		return r
	if _act_ability_id != &"":
		var src: GameObject = state.objects.get(_cast_source)
		var ab: Ability = _ability_on(src, _act_ability_id)
		return _begin_ability_payment(action.player_id, src, ab, action.extra)
	var obj: GameObject = state.objects.get(_cast_source)
	var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
	return _begin_payment(action.player_id, def, action.extra)


func _same_slot_group(a: Dictionary, b: Variant) -> bool:
	return b is Dictionary and bool((b as Dictionary).get("optional", false)) and str(a.get("kind", "")) == str((b as Dictionary).get("kind", "")) \
		and JSON.stringify(a.get("query", {})) == JSON.stringify((b as Dictionary).get("query", {}))


## Of the targets `pid` could choose now, the ones they may: "While an opponent is choosing targets as part of casting a spell they control or
## activating an ability they control, that player must choose at least one Flagbearer on the battlefield if able." `chosen` are the targets
## before it, `later` the slots after it (one of those that has to be filled can take the Flagbearer too), `slot` the one asked about: when it is
## given, `open` needs only the target meant.
func flag_first(pid: int, open: Array, chosen: Array, later: Array, source_id: int, slot: Dictionary = {}) -> Array:
	var asked := RuleWords.standing(state, "flagbearer").any(func(row: Array) -> bool: return (row[0] as GameObject).controller_id != pid)
	if not asked:
		return open
	var is_flag := func(id: Variant) -> bool:
		var o: GameObject = state.objects.get(int(id))
		return o != null and o.zone == EngineEnums.ZoneId.BATTLEFIELD and layers.has_subtype(state, o, "Flagbearer")
	if chosen.any(is_flag) or later.any(func(q: Variant) -> bool: return q is Dictionary and not bool((q as Dictionary).get("optional", false)) \
			and targeting.legal_ids(self, q, source_id).any(is_flag)):
		return open
	var able := open.any(is_flag) if slot.is_empty() else targeting.legal_ids(self, slot, source_id).any(func(id: Variant) -> bool:
		return is_flag.call(id) and not TargetingManager.taken(slot, chosen, int(id)) and TargetingManager.fits_with(self, slot, chosen, int(id)))
	return open.filter(is_flag) if able else open


## What the slot being filled can still take: legal, not chosen already, and - for strive - only while one more target can be paid for.
func _slot_choices(q: Dictionary) -> Array:
	var out: Array = []
	var spell: GameObject = state.objects.get(_cast_source)
	if _act_ability_id == &"" and _strive_cost(spell) != "" and _cast_targets.any(func(t) -> bool: return int(t) != TargetingManager.NO_TARGET):
		var pid := int(state.awaiting.get("player_id", spell.controller_id))
		_cast_targets.append(0)
		var more: Dictionary = kw.plan(pid, spell, _cast_extra)
		_cast_targets.pop_back()
		if not more.has("cost") or not can_afford_spell(pid, spell, more.cost):
			return out
	for tid in targeting.legal_ids(self, q, _cast_source):
		if not TargetingManager.taken(q, _cast_targets, int(tid)) and TargetingManager.fits_with(self, q, _cast_targets, int(tid)) and not _aim_too_dear(int(tid)):
			out.append(tid)
	return flag_first(int(state.awaiting.get("player_id", -1)), out, _cast_targets, _cast_queries.slice(_cast_targets.size() + 1), _cast_source)


## Leaves empty the optional slots that nothing can fill (CR 115.6: "up to one target creature" with no creature around can still be
## cast). True when every slot is settled.
## A legal target nobody picked ("any target chosen at random"), or NO_TARGET.
func random_target(slot: Dictionary, source_id: int, but: Array = []) -> int:
	var open: Array = targeting.legal_ids(self, slot, source_id).filter(func(t: Variant) -> bool: return not TargetingManager.taken(slot, but, int(t)))
	if open.is_empty():
		return TargetingManager.NO_TARGET
	state.rng.shuffle(open)
	return int(open[0])


## Who picks a slot's target when it isn't its controller ("target creature of an opponent's choice", "... of defending player's choice"); -1 when
## it is.
func picker_of(slot: Dictionary, controller: int, ctx: Dictionary = {}) -> int:
	if not slot.has("picker"):
		return -1
	if str(slot["picker"]) == "TRIGGER_PLAYER":
		var about: GameObject = state.objects.get(int(ctx.get("object_id", 0)))
		return int(ctx.get("player_id", about.controller_id if about != null else controller))
	var foe := int(ctx.get("defender", -1)) if str(slot["picker"]) == "DEFENDER" else -1
	for step in range(1, state.players.size()):
		var seat := (controller + step) % state.players.size()
		if foe < 0 and not state.players[seat].lost:
			foe = seat
	return foe


## The target a seat that isn't a person picks.
func picked_by(slot: Dictionary, source_id: int, foe: int, effects: Array, but: Array = []) -> int:
	return targeting.auto_pick(self, slot, source_id, foe, TargetingManager.slot_hostile(slot, TargetingManager.effects_hostile(effects)), but)


## What somebody else still has to pick is asked as it resolves (AbilityExecutor._pick_trigger_targets).
func _picks_to_come(entry: StackEntry) -> void:
	var waits: Array = []
	for i in mini(entry.targets.size(), entry.target_slots.size()):
		if entry.target_slots[i] is Dictionary and (entry.target_slots[i] as Dictionary).has("picker") and int(entry.targets[i]) == TargetingManager.NO_TARGET:
			waits.append({"slot": entry.target_slots[i], "at": i})
	if not waits.is_empty():
		entry.ctx["pick_slots"] = waits


func _fill_empty_slots() -> bool:
	while _cast_targets.size() < _cast_queries.size():
		var q: Dictionary = _cast_queries[_cast_targets.size()] if _cast_queries[_cast_targets.size()] is Dictionary else {}
		if q.has("picker") and targeting != null and not _slot_choices(q).is_empty():
			var from: GameObject = state.objects.get(_cast_source)
			var foe := picker_of(q, int(state.awaiting.get("player_id", from.controller_id if from != null else 0)))
			var its: Array = []
			if from != null and from.definition is CardDefinition:
				var one: Ability = _ability_on(from, _act_ability_id) if _act_ability_id != &"" else def0_spell(from)
				its = one.effects if one != null else []
			_cast_targets.append(TargetingManager.NO_TARGET if interactive_seats.has(foe) else picked_by(q, _cast_source, foe, its, _cast_targets))
			continue
		if bool(q.get("random", false)) and targeting != null:
			var luck := random_target(q, _cast_source, _cast_targets)
			if luck != TargetingManager.NO_TARGET:
				_cast_targets.append(luck)
				Events.did(self, int(state.awaiting.get("player_id", 0)), "by_chance")
				continue
		if not bool(q.get("optional", false)) or targeting == null:
			return false
		if not _slot_choices(q).is_empty():
			return false
		_cast_targets.append(TargetingManager.NO_TARGET)
	return true


func _legal_choose_targets(player_id: int) -> Array:
	var out: Array = []
	if int(state.awaiting.get("player_id", -1)) != player_id:
		return out
	if _cast_queries.is_empty() or targeting == null:
		return out
	var slot := _cast_targets.size()
	if slot >= _cast_queries.size():
		return out
	var q: Dictionary = _cast_queries[slot] if _cast_queries[slot] is Dictionary else {}
	for tid in _slot_choices(q):
		var a := GameAction.new()
		a.kind = GameAction.Kind.CHOOSE_TARGETS
		a.player_id = player_id
		a.object_id = _cast_source
		a.targets = [tid]
		out.append(a)
	if bool(q.get("optional", false)):
		var none := GameAction.new()
		none.kind = GameAction.Kind.CHOOSE_TARGETS
		none.player_id = player_id
		none.object_id = _cast_source
		none.targets = [TargetingManager.NO_TARGET]
		out.append(none)
	return out


func _is_land(obj: GameObject) -> bool:
	return obj != null and obj.definition is CardDefinition and (obj.definition as CardDefinition).is_land()


## Combat damage step (CR 510). With first or double strike in combat there are two
## damage steps (CR 510.4); both run here, with state-based actions in between.
## Damage is assigned automatically: lethal to each blocker in declared order, the rest
## to the last blocker, or to the player when the attacker has trample (CR 510.1c, 702.19).
## Returns false when it stopped to ask the attacking player how to divide damage (see _combat_damage_prepare); the answer
## calls it again and it carries on from the pass it was at. In a game (CombatState.by_steps) it also stops after the first of two
## passes: what triggered resolves and players may act before the second (TurnManager._finish_step_and_enter_next).
func apply_combat_damage() -> bool:
	combat_damage_paused = false
	if not (state.combat is CombatState):
		return true
	if state.players.is_empty():
		return true
	var cs := state.combat as CombatState
	if cs.damage_passes_done == 0:
		cs.damage_split = _combat_has_first_strike(cs)
		cs.struck_first = []
		if cs.damage_split:
			for aid in cs.attacker_ids:
				for id in [aid] + _blocker_ids(cs, int(aid)):
					if _strikes_first(state.objects.get(int(id))) and not cs.struck_first.has(int(id)):
						cs.struck_first.append(int(id))
	var split := cs.damage_split
	if split and cs.damage_passes_done < 1:
		if not _combat_damage_prepare(cs, true, true):
			combat_damage_paused = true
			return false
		_combat_damage_pass(cs, true, true)
		cs.damage_passes_done = 1
		if sba != null:
			sba.check(self)
		if cs.by_steps:
			return true
	if cs.damage_passes_done < 2:
		if not _combat_damage_prepare(cs, false, split):
			combat_damage_paused = true
			return false
		_combat_damage_pass(cs, false, split)
		cs.damage_passes_done = 2
		if sba != null:
			sba.check(self)
	return true


## True while combat damage is waiting for the attacking player to divide it.
var combat_damage_paused := false


## Before any damage is dealt in a pass: an attacker that a person controls and that is blocked by several creatures (or has
## trample) asks how to divide its damage (CR 510.1c: as that player chooses; with trample, lethal to every blocker first).
## Returns false after putting the first such question up. Bots, and every other case, use the automatic split.
func _combat_damage_prepare(cs: CombatState, first_pass: bool, split: bool) -> bool:
	if not AbilityExecutor.Gannet.before_combat_damage(self, cs, first_pass, split):
		return false
	var bands: Array = Bands.of(self, cs)
	for aid in cs.attacker_ids:
		if bands.any(func(b: Array) -> bool: return b.has(int(aid))):
			continue
		var attacker: GameObject = state.objects.get(int(aid))
		if attacker == null or attacker.zone != EngineEnums.ZoneId.BATTLEFIELD or not _deals_damage_now(attacker, first_pass, split):
			continue
		var power := _combat_amount(attacker)
		if power <= 0:
			continue
		var live := _live_blockers(cs, int(aid))
		var defender := _attacker_defender(cs, int(aid))
		var trample := has_keyword(attacker, "Trample")
		## Thorn Elemental: a person says whether it assigns its damage as though it weren't blocked (CR 510.1c).
		var ukey := _damage_key(int(aid), first_pass) + ":u"
		if has_keyword(attacker, "Assigns damage as though unblocked"):
			cs.damage_plans[ukey] = true
		## "If ~ is unblocked, you may have it assign its combat damage to a creature defending player controls." (Cunning Giant)
		var ckey := _damage_key(int(aid), first_pass) + ":c"
		if defender >= 0 and _blocker_ids(cs, int(aid)).is_empty() and has_keyword(attacker, "May strike a creature unblocked") and not cs.damage_plans.has(ckey):
			var foes: Array = executor._permanents_of(self, defender).filter(func(o: GameObject) -> bool: return is_creature_now(o))
			if not interactive_seats.has(attacker.controller_id):
				var prey := foes.filter(func(o: GameObject) -> bool: return power_of(o) >= power and _lethal_for(attacker, o) <= power)
				cs.damage_plans[ckey] = (prey[0] as GameObject).object_id if not prey.is_empty() else 0
			elif foes.is_empty():
				cs.damage_plans[ckey] = 0
			else:
				var cdec := PlayerDecision.new()
				cdec.decision_id = state.next_stack_id
				cdec.kind = &"PICK"
				cdec.player_id = attacker.controller_id
				cdec.link = "combat_strikes:" + ckey
				cdec.prompt = "%s is unblocked: have it deal its %d combat damage to a creature instead of %s?" % [(attacker.definition as CardDefinition).name, power, _attacked_name(int(aid), defender)]
				cdec.show_ids = [attacker.object_id]
				cdec.optional = true
				cdec.min_count = 0
				for foe in foes:
					cdec.candidates.append((foe as GameObject).object_id)
					cdec.info[str((foe as GameObject).object_id)] = {"label": (foe.definition as CardDefinition).name, "detail": "%d/%d" % [power_of(foe), toughness_of(foe)]}
				state.pending_decision = cdec
				state.mode = EngineEnums.EngineMode.AWAITING_DECISION
				state.awaiting = {player_id = attacker.controller_id, type = &"decision", decision_id = cdec.decision_id}
				return false
		## "You may assign ~'s combat damage divided as you choose among defending player and/or any number of creatures they control."
		if defender >= 0 and has_keyword(attacker, "Divides its damage freely"):
			var fkey := _damage_key(int(aid), first_pass) + ":f"
			if interactive_seats.has(attacker.controller_id) and not cs.damage_plans.has(fkey):
				var fdec := PlayerDecision.new()
				fdec.decision_id = state.next_stack_id
				fdec.kind = &"OPTIONAL_YES_NO"
				fdec.player_id = attacker.controller_id
				fdec.link = "combat_unblocked:" + fkey
				fdec.prompt = "Divide %s's %d combat damage as you choose among %s and their creatures?" % [(attacker.definition as CardDefinition).name, power, state.players[defender].name]
				fdec.show_ids = [attacker.object_id]
				fdec.optional = true
				state.pending_decision = fdec
				state.mode = EngineEnums.EngineMode.AWAITING_DECISION
				state.awaiting = {player_id = attacker.controller_id, type = &"decision", decision_id = fdec.decision_id}
				return false
			if not interactive_seats.has(attacker.controller_id):
				cs.damage_plans[fkey] = true
				cs.damage_plans[fkey + ":s"] = _free_split(attacker, defender, power)
			if bool(cs.damage_plans[fkey]) and not cs.damage_plans.has(fkey + ":s"):
				_ask_combat_split(attacker, executor._permanents_of(self, defender).filter(func(o: GameObject) -> bool: return is_creature_now(o)), power, false, defender, fkey + ":s",
					attacker.controller_id, true)
				return false
			if bool(cs.damage_plans[fkey]):
				continue
		if _assigns_as_unblocked(attacker) and not _blocker_ids(cs, int(aid)).is_empty() and defender >= 0 \
				and interactive_seats.has(attacker.controller_id) and not cs.damage_plans.has(ukey):
			var udec := PlayerDecision.new()
			udec.decision_id = state.next_stack_id
			udec.kind = &"OPTIONAL_YES_NO"
			udec.player_id = attacker.controller_id
			udec.link = "combat_unblocked:" + ukey
			udec.prompt = "Have %s assign its %d combat damage to %s as though it weren't blocked?" % [(attacker.definition as CardDefinition).name, power, _attacked_name(int(aid), defender)]
			udec.show_ids = [attacker.object_id]
			udec.optional = true
			state.pending_decision = udec
			state.mode = EngineEnums.EngineMode.AWAITING_DECISION
			state.awaiting = {player_id = attacker.controller_id, type = &"decision", decision_id = udec.decision_id}
			return false
		if bool(cs.damage_plans.get(ukey, false)):
			continue
		if live.is_empty() or not (live.size() >= 2 or (trample and defender >= 0)):
			continue
		var divider := _divider(cs, attacker, live, defender)
		if not interactive_seats.has(divider) or (divider != attacker.controller_id and live.size() < 2):
			continue
		var key := _damage_key(int(aid), first_pass)
		if cs.damage_plans.has(key):
			continue
		_ask_combat_split(attacker, live, power, trample and divider == attacker.controller_id, defender, key, divider)
		return false
	return true


## Who divides an attacker's combat damage: its controller, or the defending player when a creature blocking it has banding (CR 702.22j) or
## "Rather than the attacking player, you assign the combat damage of each creature attacking you."
func _divider(cs: CombatState, attacker: GameObject, live: Array, defender: int) -> int:
	if defender < 0 or live.is_empty():
		return attacker.controller_id
	if Bands.divides(self, live):
		return defender
	if int(cs.attacked.get(attacker.object_id, 0)) == 0 and RuleWords.standing(state, "guard_assigns").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == defender):
		return defender
	return attacker.controller_id


## "You may have ~ assign its combat damage as though it weren't blocked." (Thorn Elemental, Lone Wolf, Rhinos)
func _assigns_as_unblocked(attacker: GameObject) -> bool:
	if _printed_line(attacker, "you may have ~ assign its combat damage as though it weren't blocked") or has_keyword(attacker, "Can assign damage as though unblocked") \
			or has_keyword(attacker, "Assigns damage as though unblocked"):
		return true
	## Indomitable Might: "Enchanted creature's controller may have it assign its combat damage as though it weren't blocked."
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for aid in (bf.object_ids if bf != null else []):
		var aura: GameObject = state.objects.get(aid)
		if aura != null and aura.attached_to == attacker.object_id \
				and _printed_line(aura, "enchanted creature's controller may have it assign its combat damage as though it weren't blocked"):
			return true
	return false


func _damage_key(attacker_id: int, first_pass: bool) -> String:
	return "%d:%d" % [attacker_id, 1 if first_pass else 2]


func _live_blockers(cs: CombatState, attacker_id: int) -> Array:
	var live: Array = []
	for bid in _blocker_ids(cs, attacker_id):
		var candidate: GameObject = state.objects.get(int(bid))
		if candidate != null and candidate.zone == EngineEnums.ZoneId.BATTLEFIELD:
			live.append(candidate)
	return live


## The automatic split: lethal to each blocker in order, the rest to the last blocker, or to the player with trample.
## {blocker id or the player's target id: amount}
func _default_assignment(attacker: GameObject, live: Array, power: int, trample: bool, defender: int) -> Dictionary:
	var out := {}
	var remaining := power
	for i in live.size():
		if remaining <= 0:
			break
		var target_blocker: GameObject = live[i]
		var amount := remaining
		if trample or i < live.size() - 1:
			amount = mini(remaining, _lethal_for(attacker, target_blocker))
		if amount > 0:
			out[target_blocker.object_id] = amount
			remaining -= amount
	if trample and remaining > 0 and defender >= 0:
		out[TargetingManager.encode_player(defender)] = remaining
	return out


## What a bot does with damage it may divide freely: the player if that wins, else the best creatures it can kill, the rest to the player.
func _free_split(attacker: GameObject, defender: int, power: int) -> Dictionary:
	var face := TargetingManager.encode_player(defender)
	if state.players[defender].life <= power:
		return {face: power}
	var out := {}
	var left := power
	var foes: Array = executor._permanents_of(self, defender).filter(func(o: GameObject) -> bool: return is_creature_now(o) and not has_keyword(o, "Indestructible"))
	foes.sort_custom(func(a: GameObject, b: GameObject) -> bool: return power_of(a) > power_of(b))
	for o in foes:
		var need := _lethal_for(attacker, o)
		if need > 0 and need <= left:
			out[(o as GameObject).object_id] = need
			left -= need
	if left > 0:
		out[face] = left
	return out


func _ask_combat_split(attacker: GameObject, live: Array, power: int, trample: bool, defender: int, key: String, divider: int, free: bool = false) -> void:
	var dec := PlayerDecision.new()
	dec.decision_id = state.next_stack_id
	dec.kind = &"DISTRIBUTE"
	dec.player_id = divider
	dec.stack_id = 0
	dec.link = "combat:" + key
	var atk_name := (attacker.definition as CardDefinition).name if attacker.definition is CardDefinition else "Attacker"
	dec.prompt = "%s deals %d combat damage: divide it." % [atk_name, power]
	dec.total = power
	dec.min_count = 0
	dec.max_count = power
	dec.show_ids = [attacker.object_id]
	for b in live:
		var bo := b as GameObject
		var lethal := _lethal_for(attacker, bo)
		dec.candidates.append(bo.object_id)
		dec.show_ids.append(bo.object_id)
		dec.info[str(bo.object_id)] = {"label": (bo.definition as CardDefinition).name if bo.definition is CardDefinition else "Blocker",
			"detail": "%d/%d, %d to be lethal" % [_power_of(bo), _toughness_of(bo), lethal], "lethal": lethal}
	if trample and defender >= 0:
		var pid_key := TargetingManager.encode_player(defender)
		dec.candidates.append(pid_key)
		dec.info[str(pid_key)] = {"label": _attacked_name(attacker.object_id, defender), "detail": "trample: only after every blocker has lethal", "lethal": 0, "player": true}
	if free:
		dec.candidates.append(TargetingManager.encode_player(defender))
		dec.info[str(TargetingManager.encode_player(defender))] = {"label": state.players[defender].name, "detail": "%d life" % state.players[defender].life, "lethal": 0}
	var auto := _free_split(attacker, defender, power) if free else (_default_assignment(attacker, live, power, trample, defender) if divider == attacker.controller_id else _kind_split(power, live))
	var auto_str := {}
	for k in auto.keys():
		auto_str[str(k)] = auto[k]
	dec.info["default"] = auto_str
	state.pending_decision = dec
	state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	state.awaiting = {player_id = divider, type = &"decision", decision_id = dec.decision_id}


## The split a defending player wants: as few of the blockers as possible die. {blocker id: amount}
func _kind_split(power: int, live: Array) -> Dictionary:
	var spread := _spread_damage(power, live)
	var out := {}
	for o in spread:
		out[(o as GameObject).object_id] = int(spread[o])
	return out


func _attacked_name(attacker_id: int, defender: int) -> String:
	var o := AttackTargets.thing(self, attacker_id)
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else str(state.players[defender].name)


## The damage an attacker deals to what it's attacking: the player, or the planeswalker or battle (nothing when that isn't there any more,
## CR 506.4c). Trample over planeswalkers: what's more than its loyalty goes to its controller (CR 702.19c).
func _strike(attacker: GameObject, defender: int, amount: int) -> void:
	if not AttackTargets.aimed(self, attacker.object_id):
		_combat_damage_to_player(attacker, defender, amount)
		return
	var o := AttackTargets.thing(self, attacker.object_id)
	if o == null:
		return
	var past := 0
	if is_planeswalker_now(o) and has_keyword(attacker, "Trample over planeswalkers"):
		past = maxi(0, amount - int(o.counters.get("loyalty", 0)))
	if amount - past > 0:
		_combat_damage_to_object(attacker, o, amount - past)
	if past > 0:
		_combat_damage_to_player(attacker, defender, past)


func _combat_has_first_strike(cs: CombatState) -> bool:
	for aid in cs.attacker_ids:
		var obj: GameObject = state.objects.get(int(aid))
		if _strikes_first(obj):
			return true
		for bid in _blocker_ids(cs, int(aid)):
			if _strikes_first(state.objects.get(int(bid))):
				return true
	return false


func _strikes_first(obj: GameObject) -> bool:
	return has_keyword(obj, "First strike") or has_keyword(obj, "Double strike")


## Whether obj deals damage in this pass. first_pass: the first-strike step.
func _deals_damage_now(obj: GameObject, first_pass: bool, split: bool) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	if not split:
		return true
	if first_pass:
		return _strikes_first(obj)
	return has_keyword(obj, "Double strike") or not (state.combat as CombatState).struck_first.has(obj.object_id)


func _blocker_ids(cs: CombatState, attacker_id: int) -> Array:
	var raw: Variant = cs.blockers.get(attacker_id, [])
	return raw if raw is Array else []


func _combat_damage_pass(cs: CombatState, first_pass: bool, split: bool) -> void:
	state.combat_damage_batch += 1
	state.next_damage_event()
	state.holding_damage += 1
	_all_combat_damage(cs, first_pass, split)
	state.holding_damage -= 1
	Shields.flush(self)


## (its damage is all dealt at the same time: what comes with a prevention waits for all of it)
func _all_combat_damage(cs: CombatState, first_pass: bool, split: bool) -> void:
	## Banding (CR 702.22): a creature that blocks one of a band blocks them all (Bands).
	var stopped := {}
	for band in Bands.of(self, cs):
		for baid in band:
			for bbid in _blocker_ids(cs, int(baid)):
				if not (stopped.get_or_add(band, []) as Array).has(int(bbid)):
					(stopped[band] as Array).append(int(bbid))
	for aid in cs.attacker_ids:
		if stopped.keys().any(func(b: Array) -> bool: return b.has(int(aid))):
			continue
		var attacker: GameObject = state.objects.get(int(aid))
		if attacker == null or attacker.zone != EngineEnums.ZoneId.BATTLEFIELD:
			continue
		var defender := _attacker_defender(cs, int(aid))
		var declared := _blocker_ids(cs, int(aid))
		var live: Array = []
		for bid in declared:
			var candidate: GameObject = state.objects.get(int(bid))
			if candidate != null and candidate.zone == EngineEnums.ZoneId.BATTLEFIELD:
				live.append(candidate)
		## Blockers strike back.
		for striker in live:
			if _deals_damage_now(striker, first_pass, split):
				var back := _combat_amount(striker)
				if back > 0:
					_combat_damage_to_object(striker, attacker, back)
		if not _deals_damage_now(attacker, first_pass, split):
			continue
		var power := _combat_amount(attacker)
		if power <= 0:
			continue
		## (divided freely among the defending player and their creatures: Butcher Orgg)
		var fkey := _damage_key(int(aid), first_pass) + ":f"
		if bool(cs.damage_plans.get(fkey, false)) and cs.damage_plans.get(fkey + ":s") is Dictionary:
			var shares: Dictionary = cs.damage_plans[fkey + ":s"]
			for hit in shares:
				var struck: GameObject = state.objects.get(int(hit))
				if TargetingManager.decode_player(int(hit)) >= 0:
					_combat_damage_to_player(attacker, defender, int(shares[hit]))
				elif struck != null and struck.zone == EngineEnums.ZoneId.BATTLEFIELD:
					_combat_damage_to_object(attacker, struck, int(shares[hit]))
			continue
		if declared.is_empty():
			var prey: GameObject = state.objects.get(int(cs.damage_plans.get(_damage_key(int(aid), first_pass) + ":c", 0)))
			if prey != null and prey.zone == EngineEnums.ZoneId.BATTLEFIELD:
				_combat_damage_to_object(attacker, prey, power)
			elif defender >= 0:
				_strike(attacker, defender, power)
			continue
		## Thorn Elemental (CR 510.1c): all of it to the player as though it weren't blocked, if its controller chose so (a bot does
		## when it couldn't kill every blocker anyway).
		if _assigns_as_unblocked(attacker) and defender >= 0:
			var ukey := _damage_key(int(aid), first_pass) + ":u"
			var go_face: bool
			if cs.damage_plans.has(ukey):
				go_face = bool(cs.damage_plans[ukey])
			else:
				var need := 0
				for lb in live:
					need += _lethal_for(attacker, lb as GameObject)
				go_face = live.is_empty() or need > power
			if go_face:
				_strike(attacker, defender, power)
				continue
		var trample := has_keyword(attacker, "Trample")
		## The attacking player's own split if they made one, else the automatic one. A blocked creature with no blockers left
		## deals no damage unless it has trample (CR 509.1h).
		var plan: Variant = cs.damage_plans.get(_damage_key(int(aid), first_pass))
		var guarded := _divider(cs, attacker, live, defender) != attacker.controller_id
		var assignment: Dictionary = plan if plan is Dictionary else (_kind_split(power, live) if guarded else _default_assignment(attacker, live, power, trample, defender))
		for b2 in live:
			var share := int(assignment.get((b2 as GameObject).object_id, 0))
			if share > 0:
				_combat_damage_to_object(attacker, b2 as GameObject, share)
		var to_player := int(assignment.get(TargetingManager.encode_player(defender), 0)) if defender >= 0 else 0
		if trample and to_player > 0:
			_strike(attacker, defender, to_player)
	for whole in stopped:
		_band_damage(cs, whole, stopped[whole], first_pass, split)


## A blocked band: each blocker's damage is assigned among the band by the attacking player, and when a blocker
## has banding the defending player assigns the attackers' damage among the blockers (CR 702.22). Both are
## assigned automatically: damage goes where it kills nothing if it can.
func _band_damage(cs: CombatState, band: Array, blocker_ids: Array, first_pass: bool, split: bool) -> void:
	var members: Array = []
	for aid in band:
		var a: GameObject = state.objects.get(int(aid))
		if a != null and a.zone == EngineEnums.ZoneId.BATTLEFIELD:
			members.append(a)
	var blockers: Array = []
	for bid in blocker_ids:
		var b: GameObject = state.objects.get(int(bid))
		if b != null and b.zone == EngineEnums.ZoneId.BATTLEFIELD:
			blockers.append(b)
	if members.is_empty() or blockers.is_empty():
		return
	for striker in blockers:
		if _deals_damage_now(striker, first_pass, split):
			var back := _combat_amount(striker)
			if back > 0:
				var spread := _spread_damage(back, members)
				for o in spread.keys():
					_combat_damage_to_object(striker, o, int(spread[o]))
	var blocker_banding: bool = Bands.divides(self, blockers)
	for member in members:
		if not _deals_damage_now(member, first_pass, split):
			continue
		var power := _combat_amount(member)
		if power <= 0:
			continue
		if blocker_banding:
			var spread2 := _spread_damage(power, blockers)
			for o2 in spread2.keys():
				_combat_damage_to_object(member, o2, int(spread2[o2]))
			continue
		var remaining := power
		for i in blockers.size():
			if remaining <= 0:
				break
			var amount := remaining if i == blockers.size() - 1 and not has_keyword(member, "Trample") else mini(remaining, _lethal_for(member, blockers[i]))
			if amount > 0:
				_combat_damage_to_object(member, blockers[i], amount)
				remaining -= amount


## Splits `amount` damage over `group` so that as little as possible is lethal. Returns {GameObject: damage}.
func _spread_damage(amount: int, group: Array) -> Dictionary:
	var order := group.duplicate()
	order.sort_custom(func(a, b) -> bool: return (_toughness_of(a) - a.damage_marked) > (_toughness_of(b) - b.damage_marked))
	var out := {}
	var left := amount
	for o in order:
		var cap := maxi(0, _toughness_of(o) - o.damage_marked - 1)
		var give := mini(left, cap)
		if give > 0:
			out[o] = give
			left -= give
	if left > 0 and not order.is_empty():
		var last: GameObject = order[order.size() - 1]
		out[last] = int(out.get(last, 0)) + left
	return out


## Damage that counts as lethal for assignment (CR 702.2c for deathtouch).
func _lethal_for(source: GameObject, target: GameObject) -> int:
	if has_keyword(source, "Deathtouch"):
		return 0 if target.deathtouch_damage else 1
	return maxi(0, lethal_size(target) - target.damage_marked)


## How much damage is lethal to it: its toughness, or its power under "Lethal damage dealt to creatures you control is determined by their power
## rather than their toughness." (Zilortha)
func lethal_size(obj: GameObject) -> int:
	for rule in RuleWords.standing(state, "lethal_by_power"):
		if (rule[0] as GameObject).controller_id == obj.controller_id:
			return power_of(obj)
	return _toughness_of(obj)


## Damage from a spell or ability, or a fight (CR 120.3). Deathtouch and lifelink still count. Returns the damage dealt.
func damage_object(source: GameObject, target: GameObject, amount: int) -> int:
	var dealt := _damage_object(source, target, amount)
	Shields.flush(self)
	return dealt


## "For each 1 damage that would be dealt to ~, if it has a +1/+1 counter on it, remove a +1/+1 counter from it and prevent that 1 damage."
## (damage that can't be prevented is dealt all the same, and the counters still go)
func _soaked(source: GameObject, target: GameObject, amount: int) -> int:
	for p in RuleWords.standing(state, "soaks"):
		if p[0] != target:
			continue
		var kind := str((p[1] as Dictionary)["soaks"])
		var off := mini(amount, int(target.counters.get(kind, 0)))
		if off > 0:
			KeywordEffects._counters(target, kind, -off)
			amount -= off if not _unpreventable(source.object_id if source != null else 0, false, target) else 0
	return amount


func _damage_object(source: GameObject, target: GameObject, amount: int) -> int:
	if amount <= 0 or target == null or target.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return 0
	## CR 702.16e: damage from a source with a color the target has protection from is prevented.
	var before := _as_pale(source.object_id if source != null else 0)
	var kept_off := protected_from(target, source) and not _unpreventable(source.object_id, false, target)
	state.pale_source = before
	if kept_off:
		return 0
	## (prevented damage isn't dealt: no deathtouch, lifelink or "dealt damage" for it, CR 615.1)
	var room := damage_room(source, target)
	var tough := _toughness_of(target) if _is_creature_now(target) else -1
	amount = _soaked(source, target, amount)
	amount = _mark_damage(source, target, amount)
	if amount <= 0:
		return 0
	if source != null and is_planeswalker_now(target):
		kw.hurt_ever(source, target.object_id)
	## "Whenever a creature dealt damage by ~ this turn dies" (Sengir Vampire, Blood Cultist): who damaged it, this turn.
	_note_damaged_by(source, target)
	if source != null and has_keyword(source, "Deathtouch"):
		target.deathtouch_damage = true
	state.log.append(EngineEnums.EventType.DAMAGE, source.controller_id if source != null else 0, {
		to_object = target.object_id,
		amount = amount,
		object_id = source.object_id if source != null else 0,
		by = source,
		## (as it was, for "whenever ~ is dealt damage" if this damage destroys it)
		to_def = target.definition,
		to_controller = target.controller_id,
		to_ref = target,
		to_toughness = tough,
		excess = _note_excess(target, amount - room),
		aims = _aims_of(source),
	})
	if source != null:
		_apply_lifelink(source, amount)
		if source != target and is_creature_now(target):
			source.marks["hurt_creature_turn"] = state.turn_number
	return amount


## How much damage from `source` a permanent takes before the rest is excess damage (CR 120.10).
func damage_room(source: GameObject, target: GameObject) -> int:
	if _is_creature_now(target):
		return _lethal_for(source, target) if source != null else maxi(0, _toughness_of(target) - target.damage_marked)
	if is_planeswalker_now(target):
		return int(target.counters.get("loyalty", 0))
	if AttackTargets.is_battle_now(self, target):
		return int(target.counters.get("defense", 0))
	return 1 << 30


func _note_excess(target: GameObject, n: int) -> int:
	if n <= 0:
		return 0
	target.marks["excess"] = n + (int(target.marks.get("excess", 0)) if int(target.marks.get("excess_turn", -1)) == state.turn_number else 0)
	target.marks["excess_turn"] = state.turn_number
	note_fact(target.controller_id, "excess")
	return n


## Who dealt damage to this creature this turn, combat damage too ("Whenever a creature dealt damage by ~ this turn dies").
func _note_damaged_by(source: GameObject, target: GameObject) -> void:
	if source == null:
		return
	var by: Dictionary = target.marks.get("damaged_by", {})
	if int(target.marks.get("damaged_by_turn", -1)) != state.turn_number:
		by = {}
	by[source.object_id] = source.controller_id
	## (what dealt it, as it was: "if a Giant, Wizard, or spell you controlled dealt damage to it this turn")
	if int(target.marks.get("damaged_by_turn", -1)) != state.turn_number:
		target.marks["hurt_by"] = []
	var looks := layers.snapshot(state, source) if source.zone == EngineEnums.ZoneId.BATTLEFIELD else {}
	(target.marks.get_or_add("hurt_by", []) as Array).append({"by": source.controller_id, "spell": source.zone == EngineEnums.ZoneId.STACK,
		"kinds": Array(looks.get("subtypes", [])), "all": bool(looks.get("every_type", false))})
	target.marks["damaged_by"] = by
	target.marks["damaged_by_turn"] = state.turn_number
	(target.marks.get_or_add("ever_hit_by", {}) as Dictionary)[source.object_id] = true


## Damage to a creature: marked damage, or -1/-1 counters when the source has infect (CR 702.90b) or wither (CR 702.80a).
## Returns the damage actually dealt, after prevention.
func _mark_damage(source: GameObject, target: GameObject, amount: int, combat: bool = false) -> int:
	amount = apply_prevention(target, -1, amount, source.object_id if source != null else 0, combat)
	amount = _shield_counter_stops(target, amount, source.object_id if source != null else 0, combat)
	## Absorb N (CR 702.64): N of the damage from each source is prevented, once for each time it has the keyword.
	var soaks := int(kw.kw_of(target).get("absorb", 0)) if amount > 0 else 0
	if soaks > 0 and not _unpreventable(source.object_id if source != null else 0, combat, target):
		amount = maxi(0, amount - soaks)
	if amount <= 0:
		return 0
	## CR 120.3c: damage to a planeswalker removes that many loyalty counters from it.
	## (120.3d: a battle loses defense counters; one that's a creature too also has the damage marked on it)
	var was_a := AttackTargets.kind_of(self, target)
	if was_a != "":
		var worn := "loyalty" if was_a == AttackTargets.PLANESWALKER else "defense"
		## "if damage dealt to a planeswalker ... would result in all loyalty counters on it being removed, instead all but one of those counters are
		## removed" (Deification)
		var keeps := 1 if worn == "loyalty" and int(target.counters.get(worn, 0)) > 0 and RuleWords.standing(state, "loyalty_floor").any(func(r: Array) -> bool:
			return Query._matches(target, r[0], r[1]["loyalty_floor"]) and layers.condition_met(state, r[0], (r[1] as Dictionary).get("condition", {}))) else 0
		target.counters[worn] = maxi(keeps, int(target.counters.get(worn, 0)) - amount)
		if not _is_creature_now(target):
			return amount
	if source != null and (has_keyword(source, "Infect") or has_keyword(source, "Wither") or not RuleWords.standing(state, "all_wither").is_empty()):
		add_counters(target, "-1/-1", amount, source.controller_id)
	else:
		## "If damage would be dealt to ~, instead that damage is dealt, but all other damage already dealt to him is healed." (what's dealt at the
		## same time isn't there yet)
		if not (combat and int(target.marks.get("healed_in", -1)) == state.combat_damage_batch) and RuleWords.standing(state, "heals_first").any(func(p: Array) -> bool: return p[0] == target):
			target.damage_marked = 0
			target.deathtouch_damage = false
		if combat:
			target.marks["healed_in"] = state.combat_damage_batch
		var blows: Dictionary = target.marks.get("blows", {}) if target.damage_marked > 0 else {}
		if source != null:
			blows[source.object_id] = int(blows.get(source.object_id, 0)) + amount
		target.marks["blows"] = blows
		target.damage_marked += amount
	## "If the creature deals damage to a creature this turn, the creature dealt damage can't be regenerated this turn. If [it] would die this turn, exile
	## that creature instead." (Runesword)
	if source != null and int(source.marks.get("rune_turn", -1)) == state.turn_number:
		target.marks["no_regen_turn"] = state.turn_number
		target.marks["exile_if_dies_turn"] = state.turn_number
	return amount


## A prevention shield's query (AbilityExecutor._shield_query): controller_id / not_controller_id are fixed player ids.
func _shield_q_matches(obj: GameObject, q_in: Dictionary) -> bool:
	var q := q_in.duplicate()
	var not_c := int(q.get("not_controller_id", -1))
	q.erase("not_controller_id")
	return _combat_q(obj, obj, q) and (not_c < 0 or obj.controller_id != not_c)


## Query._matches plus "attacking" (the combat decides, as TargetingManager.combat_ok does for targets).
func _combat_q(obj: GameObject, ref: GameObject, q_in: Dictionary) -> bool:
	var q := q_in
	if q.has("attacking"):
		var att := state.combat is CombatState and (state.combat as CombatState).attacker_ids.has(obj.object_id)
		if att != bool(q["attacking"]):
			return false
		q = q_in.duplicate()
		q.erase("attacking")
	return Query._matches(obj, ref, q)


## Whether a permanent's static `prevent_damage` {to: SELF | ENCHANTED | YOU | QUERY, to_query, from: ENCHANTED | QUERY, from_query,
## combat_only} covers damage from `source_id` to this target. Queries are relative to the static's permanent.
func _static_prevents(target_obj: GameObject, target_player: int, source_id: int, combat: bool = false) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	var dsrc: GameObject = state.objects.get(source_id) if source_id > 0 else null
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or (layers != null and layers.loses_abilities(state, o)):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(o, "prevent_damage"):
				continue
			## (one shield, or several: "... dealt to and dealt by enchanted creature")
			var pds: Array = ab.static_spec["prevent_damage"] if ab.static_spec["prevent_damage"] is Array else [ab.static_spec["prevent_damage"]]
			for pdv in pds:
				if _static_shield_covers(o, pdv as Dictionary, target_obj, target_player, dsrc, combat):
					return true
	return false


## One static shield of permanent `o`: does it cover damage from `dsrc` to this target?
func _static_shield_covers(o: GameObject, pd: Dictionary, target_obj: GameObject, target_player: int, dsrc: GameObject, combat: bool = false) -> bool:
	if bool(pd.get("combat_only", false)) and not combat:
		return false
	var to_ok := false
	match str(pd.get("to", "")):
		"SELF":
			to_ok = target_obj != null and target_obj.object_id == o.object_id
		"ENCHANTED":
			to_ok = target_obj != null and o.attached_to == target_obj.object_id
		"YOU":
			to_ok = target_obj == null and target_player == o.controller_id
		"QUERY":
			to_ok = target_obj != null and target_obj.zone == EngineEnums.ZoneId.BATTLEFIELD and _combat_q(target_obj, o, pd.get("to_query", {}) as Dictionary)
		"ANY":
			to_ok = true
	if not to_ok:
		return false
	match str(pd.get("from", "ANY")):
		"ANY":
			return true
		"SELF":
			return dsrc != null and dsrc.object_id == o.object_id
		"ENCHANTED":
			return dsrc != null and o.attached_to == dsrc.object_id
		"QUERY":
			return dsrc != null and _combat_q(dsrc, o, pd.get("from_query", {}) as Dictionary)
	return false


## Damage prevention shields (CR 615): what is left of `amount` after the shields that cover this target. Shields end with the turn.
## ... and then what "deals double that damage instead" and the like make of the rest (CR 616.1: whoever would be dealt the damage picks
## the order, and preventing first is best for them).
const DamageMods := preload("res://engine/replacement/damage_mods.gd")

const Shields := preload("res://engine/replacement/shields.gd")


## "Whenever damage that would be dealt to you is prevented": that much of it was.
func told_spared(pid: int, n: int) -> void:
	if n > 0:
		Events.tell(self, "EV_SPARED", {"player": pid, "n": n})


func apply_prevention(target_obj: GameObject, target_player: int, amount: int, source_id: int = 0, combat: bool = false) -> int:
	if amount > 0:
		for masked in [target_obj, state.objects.get(source_id)]:
			if masked != null and (masked as GameObject).marks.has("masked"):
				(masked as GameObject).unmask()
	var before := _as_pale(source_id)
	var still := _left_after_prevention(target_obj, target_player, amount, source_id, combat)
	if target_obj == null and target_player >= 0 and still < amount:
		told_spared(target_player, amount - still)
	still = Shields.left(self, target_obj, target_player, still, source_id, combat)
	still = DamageMods.changed(self, target_obj, target_player, still, source_id, combat)
	state.pale_source = before
	return still


func _toll_of(on: StackEntry) -> int:
	var it: GameObject = AbilityExecutor.StackEffects.object_of(self, on)
	return int(KeywordRules.static_of(it.definition as CardDefinition, "stack_toll", 0)) if it != null and on.kind == StackEntry.Kind.SPELL else 0


## "Black and/or red permanents and spells are colorless sources of damage." (Ghostly Flame): while damage is dealt, that source has no
## color (GameObject.colors_now). Gives back what was there before, to be put back afterwards.
func _as_pale(source_id: int) -> int:
	var before: int = state.pale_source
	state.pale_source = 0
	var src: GameObject = state.objects.get(source_id)
	if src == null:
		return before
	var hues := Array(src.colors_now())
	if not hues.is_empty() and RuleWords.standing(state, "pale_sources").any(func(p: Array) -> bool: return (p[1]["pale_sources"] as Array).any(func(h: String) -> bool: return hues.has(h))):
		state.pale_source = source_id
	return before


## Shield counters (CR 122.1c): "If damage would be dealt to this permanent, prevent that damage and remove a shield counter from it." All the
## combat damage dealt at the same time takes one counter. Damage that can't be prevented is dealt, and the counter still goes (CR 615.12).
func _shield_counter_stops(target: GameObject, amount: int, source_id: int, combat: bool) -> int:
	if amount <= 0:
		return amount
	if int(target.marks.get("shield_used_in", -1)) == state.damage_event:
		return amount if _unpreventable(source_id, combat, target) else 0
	if not _spend_shield_counter(target):
		return amount
	target.marks["shield_used_in"] = state.damage_event
	return amount if _unpreventable(source_id, combat, target) else 0


func _spend_shield_counter(obj: GameObject) -> bool:
	var had := int(obj.counters.get("shield", 0))
	if had <= 0:
		return false
	if had == 1:
		obj.counters.erase("shield")
	else:
		obj.counters["shield"] = had - 1
	return true



## Whether damage from this source can't be prevented now.
func _unpreventable(source_id: int, combat: bool = false, target: GameObject = null) -> bool:
	## "The damage can't be prevented." (Combust): said by the effect that deals it.
	if sure_damage:
		return true
	## "Damage that would be dealt to that creature this turn can't be prevented or dealt instead to another permanent or player." (Whippoorwill)
	if target != null and int(target.marks.get("sure_hurt", -1)) == state.turn_number:
		return true
	## "Damage can't be prevented." (Leyline of Punishment, Everlasting Torment), "Combat damage that would be dealt by creatures you
	## control can't be prevented." (Questing Beast): static `unpreventable` {from, combat}
	for hit in RuleWords.standing(state, "unpreventable"):
		var un: Variant = (hit[1] as Dictionary)["unpreventable"]
		if un is Dictionary and (not bool((un as Dictionary).get("combat", false)) or combat) \
				and DamageMods._from_ok(self, hit[0], (un as Dictionary).get("from", {}), state.objects.get(source_id)):
			return true
	## "Damage can't be prevented this turn." (a spell's effect for the rest of the turn)
	if int(state.turn_marks.get("no_prevention", -1)) == state.turn_number:
		return true
	## "If X is 5 or more, ~ can't be countered and the damage can't be prevented." (Banefire): the source's own damage.
	var own_src: GameObject = state.objects.get(source_id)
	if own_src != null and own_src.definition is CardDefinition:
		for pa in (own_src.definition as CardDefinition).abilities:
			var pab := pa as Ability
			if pab != null and pab.kind == &"STATIC" and pab.static_spec.get("unpreventable") is bool and bool(pab.static_spec["unpreventable"]) \
					and layers.condition_met(state, own_src, pab.static_spec.get("condition", {})):
				return true
	return false


func _left_after_prevention(target_obj: GameObject, target_player: int, amount: int, source_id: int = 0, in_combat: bool = false) -> int:
	if amount > 0 and _unpreventable(source_id, in_combat, target_obj):
		return amount
	## A player with protection from the source (CR 702.16e)
	if amount > 0 and target_obj == null and target_player >= 0 and source_id != 0 and PlayerWards.protected(self, target_player, state.objects.get(source_id)):
		return 0
	## Static prevention (OracleIr static `prevent_damage`): "Prevent all damage that would be dealt to ~ by creatures." / "... to
	## creatures you control" / "... by enchanted creature" / "Prevent all combat damage that would be dealt to you by ..." (CR 615).
	if amount > 0 and _static_prevents(target_obj, target_player, source_id, in_combat):
		return 0
	if amount <= 0 or state.prevention.is_empty():
		return amount
	for sh in state.prevention:
		var d: Dictionary = sh
		if d.has("shield"):
			continue
		if bool(d.get("combat_only", false)) and not in_combat:
			continue
		var covers := false
		match str(d.get("to", "ANY")):
			"ANY":
				covers = true
			"PLAYER":
				covers = target_obj == null and target_player == int(d.get("player_id", -2))
			"OBJECT":
				covers = target_obj != null and target_obj.object_id == int(d.get("object_id", -2))
			"YOUR_STUFF":
				covers = (target_obj == null and target_player == int(d.get("player_id", -2))) or (target_obj != null and target_obj.controller_id == int(d.get("player_id", -2)))
			"FROM_OBJECT":
				## damage dealt by that object, to anything
				covers = source_id != 0 and source_id == int(d.get("object_id", -2))
			"PLAYERS":
				## "... dealt to players this turn" (Defend the Hearth)
				covers = target_obj == null
			"YOU_AND_CREATURES":
				## "... dealt to you and creatures you control this turn"
				var ypid := int(d.get("player_id", -2))
				covers = (target_obj == null and target_player == ypid) or (target_obj != null and target_obj.controller_id == ypid and _is_creature_now(target_obj))
			"FROM_QUERY":
				## "... dealt by nongreen creatures this turn" / "... by creatures target opponent controls": damage from a source that
				## matches (its controller worked out as the spell resolved: controller_id / not_controller_id)
				var fsrc: GameObject = state.objects.get(source_id) if source_id != 0 else null
				covers = fsrc != null and _shield_q_matches(fsrc, d.get("query", {}) as Dictionary)
			"TO_QUERY":
				## "... dealt to creatures you control this turn"
				covers = target_obj != null and _shield_q_matches(target_obj, d.get("to_q", {}) as Dictionary)
		## "... to you this turn by attacking creatures": only damage from those sources.
		if covers and d.get("from_q") is Dictionary:
			var fqs: GameObject = state.objects.get(source_id) if source_id != 0 else null
			covers = fqs != null and _shield_q_matches(fqs, d["from_q"] as Dictionary)
		## "The next time a source of your choice would deal damage to you" (Circle of Protection): only that source, once.
		if covers and int(d.get("source_id", 0)) != 0 and int(d["source_id"]) != source_id:
			covers = false
		if not covers:
			continue
		var n := int(d.get("n", -1))
		if bool(d.get("once", false)):
			if int(d.get("used_in", state.damage_event)) != state.damage_event:
				continue
			amount = 0
			d["used_in"] = state.damage_event
		elif n < 0:
			amount = 0
		else:
			var used := mini(n, amount)
			d["n"] = n - used
			amount -= used
		if amount <= 0:
			break
	var left: Array = []
	for sh2 in state.prevention:
		if (sh2 as Dictionary).has("shield") or int((sh2 as Dictionary).get("n", -1)) != 0:
			left.append(sh2)
	state.prevention = left
	return maxi(0, amount)



## Destroys a permanent (CR 701.8) unless indestructible, a regeneration shield (CR 701.19) or umbra armor (CR 702.89)
## replaces it. Returns true if it left the battlefield. `lethal`: it's the rules that destroy it, for the damage it has (CR 704.5g).
func destroy_permanent(obj: GameObject, lethal: bool = false) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	if has_keyword(obj, "Indestructible"):
		return false
	## "If this permanent would be destroyed as the result of an effect, instead remove a shield counter from it." (CR 122.1c)
	if not lethal and _spend_shield_counter(obj):
		return false
	## "The next time target land would be destroyed this turn, remove all damage marked on it instead." (Pyramids; not regeneration)
	var spared: Array = obj.marks.get("spared", [])
	if not spared.is_empty() and int(spared[0]) == state.turn_number and int(spared[1]) > 0:
		obj.marks["spared"] = [spared[0], int(spared[1]) - 1]
		obj.damage_marked = 0
		obj.deathtouch_damage = false
		return false
	## Umbra armor: an Aura with it on this permanent is destroyed instead and the damage is removed.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in bf.object_ids:
		var a: GameObject = state.objects.get(oid)
		if a != null and a.attached_to == obj.object_id and a.definition is CardDefinition and not layers.loses_abilities(state, a):
			var akw := kw.kw_of(a)
			if akw.has("umbra_armor") or akw.has("totem_armor") or RuleWords.standing(state, "umbra").any(func(p: Array) -> bool: return p[0] == a):
				obj.damage_marked = 0
				obj.deathtouch_damage = false
				state.zones.move(a.object_id, EngineEnums.ZoneId.GRAVEYARD, a.owner_id)
				return false
	if executor.RimEffects.guarded(self, obj):
		return false
	## "If another creature you control with a +1/+1 counter on it would be destroyed, instead remove all +1/+1 counters from it and all damage
	## already dealt to it is healed." (not regeneration: it stays untapped and in combat)
	for pair in RuleWords.standing(state, "patches_up"):
		var how: Dictionary = pair[1]["patches_up"]
		if Query._matches(obj, pair[0], how["query"]):
			obj.counters.erase(str(how["name"]))
			obj.damage_marked = 0
			obj.deathtouch_damage = false
			return false
	## "If ~ would be destroyed, regenerate it." (Clergy of the Holy Nimbus)
	if obj.regen_shields == 0 and RuleWords.standing(state, "regenerates").any(func(p: Array) -> bool: return p[0] == obj):
		obj.regen_shields = 1
	## "It can't be regenerated." (CR 701.19c): set for this turn by the spell or ability that destroys or damages it.
	if obj.regen_shields > 0 and not no_regeneration and int(obj.marks.get("no_regen_turn", -1)) != state.turn_number and not _hit_for_good(obj):
		obj.regen_shields -= 1
		executor.EdgeEffects.shield_used(self, obj)
		obj.tapped = true
		obj.damage_marked = 0
		obj.deathtouch_damage = false
		if state.combat is CombatState:
			var cs := state.combat as CombatState
			cs.attacker_ids.erase(obj.object_id)
			cs.drop_blocker(obj.object_id)
		return false
	state.destroying = not lethal
	## ("If a noncreature permanent under your control was destroyed this turn by a spell or ability an opponent controlled")
	var victim_of := obj.controller_id if not lethal and not is_creature_now(obj) and Events.acting(self) >= 0 and Events.acting(self) != obj.controller_id else -1
	state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	var fell := not state.objects.has(obj.object_id)
	state.destroying = false
	if fell and victim_of >= 0:
		note_fact(victim_of, "wrecked")
	return fell


## Words for the table about a permanent's status (monstrous, saddled, exerted ...); filled in as keywords add them.
func designations(obj: GameObject) -> Array:
	var out: Array = []
	if obj == null:
		return out
	if obj.gift_promised:
		out.append("gift promised")
	if obj.cast_mode == "impending" and int(obj.counters.get("time", 0)) > 0:
		out.append("impending")
	if obj.sacrifice_at_end:
		out.append("sacrificed at end")
	if obj.unearthed:
		out.append("unearthed")
	if obj.bestowed:
		out.append("bestowed")
	if not obj.merged.is_empty():
		out.append("mutated ×%d" % (obj.merged.size() + 1))
	if obj.regen_shields > 0:
		out.append("regenerate ×%d" % obj.regen_shields)
	if obj.sector != "":
		out.append("%s sector" % obj.sector)
	if str(obj.marks.get("noted_mana", "")) != "":
		out.append("noted %s" % str(obj.marks["noted_mana"]))
	if obj.marks.has("stored"):
		out.append("stored %s" % ", ".join(PackedStringArray((obj.marks["stored"] as Array).map(func(r: Variant) -> String: return str(r)))))
	if obj.marks.has("pile"):
		out.append("pile of %d" % (obj.marks["pile"] as Array).size())
	if int(obj.marks.get("saddled_turn", -1)) == state.turn_number:
		out.append("saddled")
	if obj.attacked_turn == state.turn_number and int(obj.marks.get("boast_turn", -1)) != state.turn_number:
		for a in _active_abilities(obj):
			if a is Ability and (a as Ability).restrictions.has("BOAST"):
				out.append("can boast")
				break
	for d in obj.marks.keys():
		## Only yes/no marks are shown; per-turn bookkeeping and per-ability flags stay hidden.
		if obj.marks[d] is bool and obj.marks[d] and not str(d).begins_with("exhausted_") and str(d) != "stolen_by_aura":
			out.append(str(d))
	return out


func is_planeswalker_now(obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	if layers != null:
		return str(layers.snapshot(state, obj, "type").get("type_line", "")).contains("Planeswalker")
	return obj.definition is CardDefinition and (obj.definition as CardDefinition).type_line.contains("Planeswalker")


## What `obj` has protection from (CR 702.16), as KeywordDb.qualities: its own keyword lines ("protection from white and from blue",
## "flying, protection from Dragons") and granted keywords ("Protection from red").
func protections(obj: GameObject) -> Array:
	return _protections(obj)


## Did an effect make it lose that keyword, whatever its own text says ("loses protection and ward until end of turn")? Those it was given
## after that are in its snapshot.
func lost_kw(obj: GameObject, kw_name: String) -> bool:
	return layers != null and (layers.snapshot(state, obj).get("losses", []) as Array).any(func(l: Variant) -> bool: return str(l[1]).to_lower() == kw_name)


func _protections(obj: GameObject) -> Array:
	var out: Array = []
	if obj == null or not (obj.definition is CardDefinition):
		return out
	var lose := layers != null and layers.loses_abilities(state, obj)
	if not lose and not obj.face_down and not lost_kw(obj, "protection"):
		for raw in (obj.definition as CardDefinition).oracle_text.split("\n"):
			## ("Void Shields — Protection from mana value 3 or less")
			var low := OracleIr.strip_ability_word(str(raw).strip_edges()).to_lower()
			var i := low.find("protection from ")
			if i < 0 or (i > 0 and not low.substr(0, i).strip_edges().ends_with(",")):
				continue
			out.append_array(KeywordDb.qualities(low.substr(i).split("(")[0].split(";")[0].strip_edges()))
	if layers != null:
		for kw in layers.snapshot(state, obj).get("keywords", PackedStringArray()):
			if str(kw).to_lower().begins_with("protection from "):
				out.append_array(KeywordDb.qualities(str(kw)))
	## "Each creature has protection from each of its colors."
	if out.any(func(q: Dictionary) -> bool: return q.has("own_colors")):
		out = out.filter(func(q: Dictionary) -> bool: return not q.has("own_colors"))
		for hue in obj.colors_now():
			out.append({"color": str(hue)})
	## "protection from each of your opponents" (CR 702.16k: from everything they control, whoever owns it)
	if out.any(func(q: Dictionary) -> bool: return q.has("foes")):
		out = out.filter(func(q: Dictionary) -> bool: return not q.has("foes"))
		for foe in state.players:
			if foe.player_id != obj.controller_id:
				out.append({"query": {"controller_id": foe.player_id}})
	return out


## "Each opponent can cast spells only any time they could cast a sorcery." (Teferi, Time Raveler)
func only_sorcery_times(player_id: int) -> bool:
	return RuleWords.standing(state, "sorcery_only").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id != player_id)


## Whether a source has one of these qualities (KeywordDb.qualities): "protection from black", "hexproof from artifacts and enchantments".
func has_quality(source: GameObject, list: Array, about: GameObject = null) -> bool:
	if list.is_empty() or source == null or not (source.definition is CardDefinition):
		return false
	var colors := source.colors_now()
	## ("hexproof from activated and triggered abilities": what comes from a permanent, or from a card elsewhere that isn't a spell itself)
	if list.any(func(q: Dictionary) -> bool: return q.has("abilities")):
		var card := source.definition as CardDefinition
		if source.zone == EngineEnums.ZoneId.BATTLEFIELD or (source.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND] and not card.is_instant() and not card.is_sorcery()):
			return true
	for q in list:
		if q.has("everything") or (q.has("color") and colors.has(str(q.color))) or (q.has("mono") and colors.size() == 1) or (q.has("multi") and colors.size() > 1):
			return true
		if (q.has("mv_min") and (source.definition as CardDefinition).cmc >= int(q.mv_min)) or (q.has("mv_max") and (source.definition as CardDefinition).cmc <= int(q.mv_max)):
			return true
		if q.has("query") and Query._matches(source, source, q.query):
			return true
		## ("protection from spells and from permanents that were cast this turn")
		if q.has("spells") and (source.zone == EngineEnums.ZoneId.STACK or source.object_id == _cast_source):
			return true
		if q.has("cast_now") and source.zone == EngineEnums.ZoneId.BATTLEFIELD and source.cast_from >= 0 and source.entered_turn == state.turn_number:
			return true
		## ("protection from that player": everything of theirs)
		if q.has("player") and source.controller_id == int(q.player):
			return true
		## ("protection from creatures your opponents control")
		if q.has("theirs") and about != null and about.controller_id != source.controller_id and Query._matches(source, source, q.theirs):
			return true
	return false


## Whether an Aura or Equipment may be on `host` (CR 704.5m, 704.5n): what its enchant ability names (or a creature, for Equipment), and
## nothing the host has protection from. "This effect doesn't remove this Aura" keeps the ones that say so.
func attachment_ok(att: GameObject, host: GameObject) -> bool:
	var def := att.definition as CardDefinition
	if def == null or host.phased_out:
		return true
	var line := layers.line_now(state, att) if layers != null and att.zone == EngineEnums.ZoneId.BATTLEFIELD else def.type_line
	## What isn't an Aura, Equipment or Fortification any more comes off and stays (CR 704.5p).
	if att.zone == EngineEnums.ZoneId.BATTLEFIELD and not att.marks.has("as_aura") and not ["Aura", "Equipment", "Fortification"].any(func(w: String) -> bool: return line.contains(w)):
		return false
	## "~ can't be equipped.", "Enchanted land can't be enchanted by other Auras."
	for ban in CombatRules.on(self, host):
		if ban.has("no_equip") and line.contains("Equipment"):
			return false
		## (Guardian Beast: "This effect doesn't remove Auras already attached to those artifacts.")
		if ban.has("no_new_enchant") and line.contains("Aura") and att.attached_to != host.object_id:
			return false
		if ban.has("no_enchant") and line.contains("Aura") and (str(ban["no_enchant"]) == "ANY" or not def.oracle_text.contains("can't be enchanted by other Auras")):
			return false
	if line.contains("Equipment") or line.contains("Fortification"):
		if not (_is_creature_now(host) if line.contains("Equipment") else Query._matches(host, att, {"type": "land"})):
			return false
		## "~ can be attached only to a legendary creature." (Konda's Banner)
		for oa in def.abilities:
			var only := oa as Ability
			if only != null and only.kind == &"STATIC" and only.static_spec.has("attach_only") and not (layers != null and layers.loses_abilities(state, att)) \
					and not Query._matches(host, att, only.static_spec["attach_only"]):
				return false
	elif line.contains("Aura"):
		var what := AttachEffects.enchants(att)
		if what != "" and not what in ["player", "opponent", "permanent"] and (att.marks.has("enchant") or not (layers != null and layers.loses_abilities(state, att))):
			var q := OracleIr.enchant_query(what)
			if not q.is_empty() and not Query._matches(host, att, q):
				return false
	if not protected_from(host, att):
		return true
	## Protection given with that rider doesn't knock off what is already there.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or (o.attached_to != host.object_id and o != host):
			continue
		var t := (o.definition as CardDefinition).oracle_text.to_lower()
		if t.contains("this effect doesn't remove this aura") and o == att:
			return true
		if t.contains("this effect doesn't remove auras") and (att.controller_id == o.controller_id or not t.contains("you control that are already")):
			return true
	return false


## True when `obj` has protection from one of `source`'s qualities.
func protected_from(obj: GameObject, source: GameObject) -> bool:
	if obj == null or source == null or not (source.definition is CardDefinition):
		return false
	## True-Name Nemesis: "~ has protection from the chosen player." (CR 702.16j: from everything that player controls)
	if obj.chosen_player >= 0 and source.controller_id == obj.chosen_player and _printed_line(obj, "has protection from the chosen player"):
		return true
	return has_quality(source, protections(obj), obj)


## A spell or an ability on the stack; "Spells and abilities can't be countered" is about both.
func entry_cant_be_countered(entry: StackEntry) -> bool:
	if entry.object_id != 0:
		return cant_be_countered(state.objects.get(entry.object_id))
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var o: GameObject = state.objects.get(oid)
		if o == null or o.face_down or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and bool(ab.static_spec.get("uncounterable_abilities", false)) and layers.condition_met(state, o, ab.static_spec.get("condition", {})) \
					and (not bool(ab.static_spec.get("mine", false)) or o.controller_id == entry.controller_id):
				return true
	return false


## Whether what is resolving now is a spell of that kind ("can't be countered by blue or black spells").
func _done_by_spell(like: Dictionary) -> bool:
	var doing: StackEntry = state.acting.back() if not state.acting.is_empty() else null
	var by: GameObject = state.objects.get(doing.object_id) if doing != null and doing.kind == StackEntry.Kind.SPELL else null
	return by != null and Query._matches(by, by, like)


## "~ can't be countered" on the spell itself (always, or while a condition holds: Banefire), "Creature spells you control can't be
## countered" (Rhythm of the Wild; static `uncounterable`), an effect for this spell or this turn (marks.uncounterable, Veil of Summer),
## or the mana that paid for it (Cavern of Souls).
func cant_be_countered(spell: GameObject) -> bool:
	if spell == null or not (spell.definition is CardDefinition):
		return false
	var def := spell.definition as CardDefinition
	for line in def.oracle_text.to_lower().split("\n"):
		var l := str(line).strip_edges()
		if l.begins_with("this spell can't be countered.") or l.begins_with("%s can't be countered." % def.name.to_lower()) or l == "~ can't be countered.":
			return true
	if bool(spell.marks.get("uncounterable", false)):
		return true
	for w in state.uncounterable:
		if not bool(w.next) and int(w.pid) == spell.controller_id and int(w.turn) == state.turn_number and Query._matches(spell, spell, w.filter) \
				and (not (w.get("by") is Dictionary) or _done_by_spell(w["by"])):
			return true
	for own in def.abilities:
		var oab := own as Ability
		if oab != null and oab.kind == &"STATIC" and bool(oab.static_spec.get("uncounterable_self", false)) \
				and layers.condition_met(state, spell, oab.static_spec.get("condition", {})):
			return true
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		for a in _active_abilities(o):
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(o, "uncounterable"):
				continue
			if (not bool(ab.static_spec.get("mine", false)) or o.controller_id == spell.controller_id) \
					and Query._matches(spell, o, ab.static_spec["uncounterable"]) and layers.condition_met(state, o, ab.static_spec.get("condition", {})):
				return true
	return false


## "The next creature spell you cast this turn can't be countered." (Insist) and mana that makes the spell it's spent on uncounterable
## (Cavern of Souls, Boseiju): marks the spell as it's cast.
func _mark_uncounterable(player_id: int, spell: GameObject) -> void:
	for i in state.uncounterable.size():
		var w: Dictionary = state.uncounterable[i]
		if bool(w.next) and int(w.pid) == player_id and int(w.turn) == state.turn_number and Query._matches(spell, spell, w.filter):
			spell.marks["uncounterable"] = true
			state.uncounterable.remove_at(i)
			break
	var mp: ManaPool = mana.pool(player_id)
	for sp in (mp.spent_specs if mp != null else []):
		var q: Variant = (sp.spec as Dictionary).get("uncounterable")
		var src: GameObject = state.objects.get(int(sp.src))
		if q is Dictionary and Query._matches(spell, src if src != null else spell, q):
			spell.marks["uncounterable"] = true
		## "When you spend this mana to cast a Dragon creature spell, scry 2." / "If that mana is spent on a creature spell, it gains haste."
		var then: Variant = (sp.spec as Dictionary).get("then")
		if then is Dictionary and _use_fits((then as Dictionary)["on"], spell, false, null, {"mode": spell.cast_mode, "kicks": 1 if spell.kicked else 0}, src):
			_mana_did(player_id, spell, src, int(sp.src), then)


## "When you spend this mana to cast a spell or activate an ability, copy that spell or ability.": the ability that was just activated.
func _mana_acted(pid: int, obj: GameObject, ab: Ability, entry: StackEntry, spent: Array) -> void:
	for sp in spent:
		var then: Variant = (sp.spec as Dictionary).get("then")
		var src: GameObject = state.objects.get(int(sp.src))
		if then is Dictionary and _use_fits((then as Dictionary)["on"], obj, true, ab, {}, src):
			_mana_did(pid, obj, src, int(sp.src), then, entry)


func _mana_did(pid: int, spell: GameObject, src: GameObject, src_id: int, then: Dictionary, acted: StackEntry = null) -> void:
	var loader := IrLoader.new()
	var abs: Array = loader.from_dict({"abilities": [then["ability"]]})
	if not loader.errors.is_empty() or abs.is_empty():
		return
	var ab := abs[0] as Ability
	var from := src
	if from == null:
		from = GameObject.new()
		from.object_id = src_id
		from.controller_id = pid
	var ctx := {object_id = spell.object_id, player_id = pid}
	var top: StackEntry = acted if acted != null else (state.stack as MagicStack).spell_entry(spell.object_id)
	if top != null:
		ctx["spell_stack_id"] = top.stack_id
	if not bool(then.get("now", false)):
		triggers._put_trigger(self, from, ab, ctx)
		return
	var doing := StackEntry.new()
	doing.kind = StackEntry.Kind.TRIGGERED
	doing.source_id = src_id
	doing.controller_id = pid
	doing.effects = ab.effects
	doing.ctx = ctx
	for fx in ab.effects:
		executor._apply(self, doing, from, fx as AbilityEffect)


## The N of a keyword line such as "Toxic 2" or "Afterlife 3" on the card, 0 if it has none.
## The number of a keyword such as toxic, every instance of it added up (CR 702.164c): the card's own ("Flying, toxic 1" too) and the
## ones effects give it.
func keyword_n(obj: GameObject, keyword: String) -> int:
	if obj == null or not (obj.definition is CardDefinition):
		return 0
	var n := 0
	var re := RegEx.create_from_string("^" + keyword + " (\\d+)$")
	if not obj.face_down and not (layers != null and layers.loses_abilities(state, obj)):
		var plain := RegEx.create_from_string("\\([^)]*\\)").sub((obj.definition as CardDefinition).oracle_text.to_lower(), "", true)
		for line in plain.split("\n"):
			for part in str(line).split(","):
				var m := re.search(str(part).strip_edges())
				if m != null:
					n += int(m.get_string(1))
	if layers != null:
		for k in layers.snapshot(state, obj).get("keywords", PackedStringArray()):
			var g := re.search(str(k).to_lower())
			if g != null:
				n += int(g.get_string(1))
		## (a token's own keywords carry the number, and so does its text: once)
		if n > 0 and not obj.face_down and not layers.loses_abilities(state, obj):
			for own in (obj.definition as CardDefinition).keywords:
				var o := re.search(str(own).to_lower())
				if o != null:
					n -= int(o.get_string(1))
	return n


## The kinds of landwalk a creature has: "island", "nonbasic land", "snow swamp" (its own, or given: "Other Merfolk have islandwalk").
func landwalks_of(obj: GameObject) -> Array:
	var out: Array = []
	if obj == null or obj.face_down:
		return out
	if not (layers != null and layers.loses_abilities(state, obj)) and obj.definition is CardDefinition:
		out.append_array((obj.definition as CardDefinition).kw().get("landwalk", []))
	for k in (layers.snapshot(state, obj).get("keywords", PackedStringArray()) if layers != null else PackedStringArray()):
		var low := str(k).to_lower()
		if low.ends_with("walk") and low != "landwalk" and not out.has(low.trim_suffix("walk")):
			out.append(low.trim_suffix("walk"))
	return out


## Landwalk (CR 702.14c): the defending player controls a land of that kind.
func _controls_land_kind(pid: int, kind: String) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.object_ids if bf != null else []):
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition) or not Query._matches(o, o, {"type": "land"}):
			continue
		var line := layers.line_now(state, o)
		var ok := true
		for w in kind.split(" ", false):
			match str(w):
				"land":
					pass
				"nonbasic":
					ok = ok and not line.contains("Basic")
				"legendary", "snow", "artifact":
					ok = ok and line.contains(str(w).capitalize())
				_:
					var sort := SubtypeDb.canonical(str(w))
					ok = ok and Query._matches(o, o, {"subtype": sort if sort != "" else str(w).capitalize()})
		if ok:
			return true
	return false


func _combat_damage_to_object(source: GameObject, target: GameObject, amount: int) -> void:
	if protected_from(target, source):
		return
	var room := damage_room(source, target)
	amount = _mark_damage(source, target, amount, true)
	if amount > 0 and source != null and is_planeswalker_now(target):
		kw.hurt_ever(source, target.object_id)
	if amount <= 0:
		return
	source.marks["dealt combat damage"] = true
	_note_damaged_by(source, target)
	if has_keyword(source, "Deathtouch"):
		target.deathtouch_damage = true
	state.log.append(EngineEnums.EventType.DAMAGE, source.controller_id, {
		to_object = target.object_id,
		amount = amount,
		object_id = source.object_id,
		by = source,
		combat = true,
		to_def = target.definition,
		to_controller = target.controller_id,
		to_ref = target,
		excess = _note_excess(target, amount - room),
	})
	_apply_lifelink(source, amount)
	if triggers != null and amount > 0 and is_creature_now(target):
		triggers.on_combat_damage_to_creature(self, source, target, amount)
	if triggers != null and AttackTargets.kind_of(self, target) != "":
		triggers.on_combat_damage_to_thing(self, source, target, amount)


func _combat_damage_to_player(source: GameObject, player_id: int, amount: int) -> void:
	if player_id < 0 or player_id >= state.players.size():
		return
	amount = apply_prevention(null, player_id, amount, source.object_id if source != null else 0, true)
	## Infect (CR 702.90b): damage to a player is poison counters instead of life loss. Toxic N (CR 702.164)
	## adds N poison counters on top of normal damage.
	if has_keyword(source, "Infect"):
		give_player_counters(player_id, "poison", amount, source.controller_id)
	else:
		RuleWords.hurt(self, player_id, amount)
	if amount > 0:
		give_player_counters(player_id, "poison", keyword_n(source, "toxic"), source.controller_id)
		source.marks["dealt combat damage"] = true
		kw.note_player_damaged(player_id, source, true, amount)
	state.log.append(EngineEnums.EventType.DAMAGE, state.active_player_id, {
		to_player = player_id,
		amount = amount,
		object_id = source.object_id,
		by = source,
		combat = true,
	})
	if triggers != null:
		triggers.on_combat_damage_to_player(self, source, player_id, amount)
	## CR 903.10a: combat damage from a commander (infect included) is tallied per commander; 21 from one
	## commander loses the game (SbaManager._check_commander_damage).
	if amount > 0:
		source.marks["hit_player_turn"] = state.turn_number
	if source.is_commander and amount > 0:
		var key := str(source.owner_id) + ":" + str((source.definition as CardDefinition).name if source.definition is CardDefinition else source.object_id)
		var prev := int(state.players[player_id].commander_damage_from.get(key, 0))
		state.players[player_id].commander_damage_from[key] = prev + amount
	_apply_lifelink(source, amount)


## Lifelink (CR 702.15b): the source's controller gains that much life.
func _apply_lifelink(source: GameObject, amount: int) -> void:
	if amount > 0 and source != null:
		source.marks["dealt_turn"] = state.turn_number
	if amount <= 0 or not has_keyword(source, "Lifelink"):
		return
	gain_life(source.controller_id, amount, source.object_id)


## The next living opponent after that player in turn order, -1 for none.
func next_opponent(pid: int) -> int:
	for step in range(1, state.players.size()):
		var foe := (pid + step) % state.players.size()
		if not state.players[foe].lost:
			return foe
	return -1


## A player gains life (CR 119.3), with what stops, adds to or multiplies it ("If you would gain life, you gain twice that much life
## instead."). `object_id`: the source, for lifelink.
func gain_life(pid: int, amount: int, object_id: int = 0) -> void:
	if amount <= 0 or pid < 0 or pid >= state.players.size() or executor.life_gain_blocked(self, pid):
		return
	## "If an opponent would gain life, that player loses that much life instead." (Tainted Remedy)
	## ("If a spell or ability would cause its controller to gain life, that player loses that much life instead.": Rain of Gore)
	if RuleWords.standing(state, "life_gain_loses").any(func(pair: Array) -> bool:
			return state.forced_by == pid if str(pair[1]["life_gain_loses"]) == "OWN_EFFECTS" else (pair[0] as GameObject).controller_id != pid):
		var lost := AbilityEffect.new()
		lost.kind = &"LOSE_LIFE"
		lost.params = {"n": amount, "who": "PID_%d" % pid}
		var by := StackEntry.new()
		by.controller_id = pid
		executor._apply(self, by, null, lost)
		return
	## "If you would gain life, draw that many cards instead." (Lich)
	if RuleWords.standing(state, "life_gain_draw").any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == pid):
		draw_n(pid, amount)
		return
	var gained := amount * executor.life_gain_mult(self, pid) + executor.life_gain_bonus(self, pid)
	state.players[pid].life += gained
	var ev := {to_player = pid, amount = gained, gain = true}
	## (the spell that did it: "Whenever a white instant or sorcery spell causes you to gain life")
	if not state.acting.is_empty() and (state.acting.back() as StackEntry).kind == StackEntry.Kind.SPELL:
		ev["by_spell"] = state.objects.get((state.acting.back() as StackEntry).object_id)
	if object_id != 0:
		ev["object_id"] = object_id
	state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, ev)


## What the spell that's resolving now was aimed at ("a spell that targets only a single creature deals damage to that creature").
func _aims_of(source: GameObject) -> Array:
	var by: StackEntry = state.acting.back() if not state.acting.is_empty() and state.acting.back() is StackEntry else null
	if by == null or source == null or by.kind != StackEntry.Kind.SPELL or by.object_id != source.object_id:
		return []
	return by.targets.filter(func(t: Variant) -> bool: return int(t) != TargetingManager.NO_TARGET)


func _submit_declare_attackers(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.step != EngineEnums.Step.DECLARE_ATTACKERS:
		r.error = "not declare attackers"
		return r
	if action.player_id != state.active_player_id:
		r.error = "not active"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	var legal := _legal_attacker_ids(action.player_id)
	var ids: Array = kw.with_goaded(action.player_id, action.extra.get("attackers", []), legal)
	for raw in ids:
		if not legal.has(int(raw)):
			r.error = "illegal attacker"
			return r
	## "~ attacks each combat if able" (Darksteel Juggernaut, Graaz): the creature is added to the attackers.
	for lid in legal:
		if not ids.has(int(lid)) and _must_attack(state.objects.get(int(lid))):
			ids.append(int(lid))
	for come in CombatRules.dragged_along(self, action.player_id, ids, legal):
		ids.append(int(come))
	## "~ can only attack alone": a creature that only has to attack stays home for the others; one you picked can't come with them.
	var picked: Array = (action.extra.get("attackers", []) as Array).map(func(x: Variant) -> int: return int(x))
	for lone_id in ids.duplicate():
		if ids.size() > 1 and CombatRules.has(self, state.objects.get(int(lone_id)), "lone_attacker"):
			if picked.has(int(lone_id)):
				r.error = "%s can only attack alone" % (state.objects[int(lone_id)].definition as CardDefinition).name
				return r
			ids.erase(lone_id)
	## (a creature that has to attack but can't alone doesn't have to when it would be the only one: CR 508.1d)
	if ids.size() == 1 and not picked.has(int(ids[0])) and _printed_alone_rule(state.objects.get(int(ids[0])), true):
		ids.clear()
	## "~ can't attack or block alone" (CR 508.1c): it needs another attacker.
	if ids.size() == 1 and _printed_alone_rule(state.objects.get(int(ids[0])), true):
		r.error = "can't attack alone"
		return r
	## "~ can't attack unless a creature with greater power also attacks"
	for few_id in ids.duplicate():
		if ids.has(few_id) and CombatRules.lonely(self, state.objects.get(int(few_id)), ids, "attack"):
			if picked.has(int(few_id)):
				r.error = "%s needs other attackers with it (read the card: right-click it)" % (state.objects[int(few_id)].definition as CardDefinition).name
				return r
			ids.erase(few_id)
	var requested_defender := int(action.extra.get("defending_player_id", -1))
	if not _is_legal_defender(action.player_id, requested_defender):
		requested_defender = _default_defender(action.player_id)
	var per: Variant = action.extra.get("defenders", {})
	var assigned := {}
	var use_map := per is Dictionary and not (per as Dictionary).is_empty()
	if use_map:
		for raw in ids:
			var oid := int(raw)
			var chosen := int((per as Dictionary).get(oid, (per as Dictionary).get(str(oid), requested_defender)))
			if not _is_legal_defender(action.player_id, chosen):
				r.error = "illegal defender"
				return r
			assigned[oid] = chosen
	## A planeswalker or battle chosen for an attacker (CR 508.1b): {attacker id: what it attacks}. Its controller (or protector) defends.
	var aims := {}
	var at_map: Variant = action.extra.get("at", {})
	if at_map is Dictionary and not (at_map as Dictionary).is_empty():
		var open := AttackTargets.open_to(self, action.player_id)
		for raw in ids:
			var what := int((at_map as Dictionary).get(int(raw), (at_map as Dictionary).get(str(raw), 0)))
			if what == 0:
				continue
			if not open.has(what):
				r.error = "That can't be attacked"
				return r
			aims[int(raw)] = what
	## (one that has to attack, but not that player: it attacks a planeswalker or battle it can)
	for raw in ids.duplicate():
		var going: GameObject = state.objects.get(int(raw))
		if picked.has(int(raw)) or aims.has(int(raw)) or CombatRules.may_attack(self, going, int(assigned.get(int(raw), requested_defender))):
			continue
		for what in AttackTargets.open_to(self, action.player_id):
			if CombatRules.may_attack(self, going, AttackTargets.defended_by(self, state.objects[what]), state.objects[what]):
				aims[int(raw)] = int(what)
				break
		if not aims.has(int(raw)):
			ids.erase(raw)
	## "Target creature attacks target opponent this turn if able.": that player, whoever was picked for it
	for raw in ids:
		var has_to := CombatRules.must_seat(self, state.objects.get(int(raw)))
		if has_to >= 0 and aims.has(int(raw)) and CombatRules.must_reach(self, state.objects.get(int(raw))) == "" and _is_legal_defender(action.player_id, has_to) and CombatRules.may_attack(self, state.objects.get(int(raw)), has_to):
			aims.erase(int(raw))
	## "Each opponent must attack you or a planeswalker you control with at least one creature": a battle won't do for all of them
	if not ids.is_empty() and ids.all(func(i: Variant) -> bool: return aims.has(int(i)) and AttackTargets.is_battle_now(self, state.objects[aims[int(i)]])):
		for pair in RuleWords.standing(state, "one_attacks"):
			var lord := (pair[0] as GameObject).controller_id
			var able: Array = ids.filter(func(i: Variant) -> bool: return CombatRules.may_attack(self, state.objects[int(i)], lord))
			if lord != action.player_id and str(pair[1]["one_attacks"]) == "YOU" and not able.is_empty():
				aims.erase(int(able[0]))
				break
	if not aims.is_empty():
		if not use_map:
			use_map = true
			for each_id in ids:
				assigned[int(each_id)] = requested_defender
		for aimer in aims:
			assigned[int(aimer)] = AttackTargets.defended_by(self, state.objects[aims[aimer]])
	## "During target opponent's next turn, creatures that player controls attack ~ if able." (Gideon Jura)
	for raw in ids:
		var one_walker: GameObject = state.objects.get(CombatRules.must_walker(self, state.objects.get(int(raw))))
		if one_walker != null and AttackTargets.open_to(self, action.player_id).has(one_walker.object_id) \
				and CombatRules.may_attack(self, state.objects.get(int(raw)), AttackTargets.defended_by(self, one_walker), one_walker):
			aims[int(raw)] = one_walker.object_id
			if not use_map:
				use_map = true
				for each_id in ids:
					assigned[int(each_id)] = requested_defender
			assigned[int(raw)] = AttackTargets.defended_by(self, one_walker)
	## "~ attacks a player each combat if able": not a planeswalker or a battle
	for raw in ids:
		var sent: GameObject = state.objects.get(int(raw))
		if aims.has(int(raw)) and CombatRules.has(self, sent, "at_players") and state.players.any(func(p: PlayerState) -> bool:
			return _is_legal_defender(action.player_id, p.player_id) and CombatRules.may_attack(self, sent, p.player_id)):
			aims.erase(int(raw))
	for raw in ids:
		var at := CombatRules.must_seat(self, state.objects.get(int(raw)))
		if at < 0 or not _is_legal_defender(action.player_id, at) or int(assigned.get(int(raw), requested_defender)) == at:
			continue
		if not use_map:
			use_map = true
			for each_id in ids:
				assigned[int(each_id)] = requested_defender
		assigned[int(raw)] = at
	## "~ can't attack you", "can't attack its owner": nor when that is the player chosen for it
	for raw in ids:
		if not CombatRules.may_attack(self, state.objects.get(int(raw)), int(assigned.get(int(raw), requested_defender)), state.objects.get(int(aims.get(int(raw), 0)))):
			r.error = "%s can't attack that %s" % [(state.objects[int(raw)].definition as CardDefinition).name, "one" if aims.has(int(raw)) else "player"]
			return r
	var whom := func(i: int) -> Array: return [int(assigned.get(i, requested_defender)), state.objects.get(int(aims.get(i, 0)))]
	## "No more than one creature can attack each combat." (those that only have to attack stay home first)
	var over := CombatRules.over_limit(self, "attack", ids, whom)
	while over > 0 and ids.any(func(i: Variant) -> bool: return not picked.has(int(i))):
		for k in range(ids.size() - 1, -1, -1):
			if not picked.has(int(ids[k])):
				ids.remove_at(k)
				break
		over = CombatRules.over_limit(self, "attack", ids, whom)
	if over > 0:
		r.error = "Too many attackers: a card on the table limits how many creatures can attack (%d too many)" % over
		return r
	_declaring = ids.map(func(i: Variant) -> int: return int(i))
	ids = _pay_attack_tax(action.player_id, ids, requested_defender, assigned, use_map, picked, aims)
	_declaring = []
	if not (state.combat is CombatState):
		state.combat = CombatState.new()
	var cs := state.combat as CombatState
	## ("if that creature had to attack this combat": goaded, or told to by a rule)
	for raw in ids:
		var told: GameObject = state.objects.get(int(raw))
		if told != null and (not told.goaded_by.is_empty() or _must_attack(told)):
			told.marks["driven_in"] = cs.get_instance_id()
	cs.attacker_ids.clear()
	cs.blockers.clear()
	cs.defenders.clear()
	cs.attacked.clear()
	cs.bands.clear()
	cs.blocks_declared = false
	for raw in ids:
		var oid := int(raw)
		cs.attacker_ids.append(oid)
		var obj: GameObject = state.objects.get(oid)
		if obj != null and obj.controller_id >= 0 and obj.controller_id < state.players.size():
			state.players[obj.controller_id].attacked_this_turn = true
		if obj != null:
			obj.attacked_turn = state.turn_number
			obj.marks["attacked_in"] = state.players[obj.controller_id].turns_taken
			obj.marks["attacked_combat"] = cs.get_instance_id()
			obj.marks["fought_turn"] = state.turn_number
			obj.marks["fought_in"] = (state.combat as CombatState).get_instance_id() if state.combat is CombatState else 0
			state.attacks_this_turn.append({"id": oid, "obj": obj, "controller": obj.controller_id, "defender": int(assigned[oid]) if use_map else requested_defender,
				"kind": AttackTargets.kind_of(self, state.objects.get(int(aims[oid]))) if aims.has(oid) else AttackTargets.PLAYER})
		if obj != null and not has_keyword(obj, "Vigilance") and not _calm(obj.controller_id):
			if not obj.tapped:
				obj.marks["attack_tap"] = true
			obj.tapped = true
		if use_map:
			cs.defenders[oid] = int(assigned[oid])
		else:
			cs.defenders[oid] = requested_defender
		if aims.has(oid):
			cs.attacked[oid] = int(aims[oid])
		var went: GameObject = state.objects.get(int(oid))
		if went != null and not aims.has(oid):
			if state.players.size() > int(cs.defenders[oid]) and int(cs.defenders[oid]) >= 0:
				state.players[int(cs.defenders[oid])].attacked_by[went.controller_id] = state.turn_number
			var seen: Array = went.marks.get("attacked_seats", []) if int(went.marks.get("attacked_seats_turn", -1)) == state.turn_number else []
			went.marks["attacked_seats"] = seen + [int(cs.defenders[oid])]
			went.marks["attacked_seats_turn"] = state.turn_number
			var raids: Dictionary = went.marks.get("raids", {})
			var combat_no: int = state.players[went.controller_id].combats
			went.marks["raids"] = {"no": combat_no, "seats": (raids["seats"] if int(raids.get("no", -1)) == combat_no else []) + [int(cs.defenders[oid])]}
	if use_map and not cs.attacker_ids.is_empty():
		cs.defending_player_id = int(cs.defenders[cs.attacker_ids[0]])
	else:
		cs.defending_player_id = requested_defender
	if not ids.is_empty():
		state.log.append(EngineEnums.EventType.ATTACK, action.player_id, {
			attackers = ids.duplicate(),
			to_player = cs.defending_player_id,
			at = aims.duplicate(),
		})
	triggers.attack_step_begins(self)
	if not Bands.declared(self, action.player_id, action.extra):
		var form := AbilityEffect.new()
		form.kind = &"FORM_BANDS"
		put_synthetic(state.objects.get(cs.attacker_ids[0]), action.player_id, [form], {"at_once": true, "back_to": action.player_id})
		do_at_once()
	r.ok = true
	return r


## The creatures attacking in a band with that one (CR 702.22, engine/combat/bands.gd).
func band_mates(object_id: int) -> Array:
	return Bands.mates(self, object_id)


func _submit_declare_blockers(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.step != EngineEnums.Step.DECLARE_BLOCKERS:
		r.error = "not declare blockers"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	if not (state.combat is CombatState) or (state.combat as CombatState).piling:
		r.error = "no combat"
		return r
	var cs := state.combat as CombatState
	var raw: Variant = action.extra.get("blockers", {})
	if not (raw is Dictionary):
		r.error = "blockers must be a dictionary"
		return r
	## (somebody else chooses the blocks: the rules for them, and what they cost, stay the defending player's)
	var boss := block_boss()
	if boss >= 0:
		if action.player_id != boss:
			r.error = "%s chooses how creatures block" % state.players[boss].name
			return r
		var theirs := GameAction.new()
		theirs.kind = action.kind
		theirs.extra = action.extra
		theirs.player_id = blocks_defender()
		action = theirs
	var next_blocks: Dictionary = cs.blockers.duplicate()
	var block_bill := {}
	var used := {}
	_declaring = []
	for listed in (raw as Dictionary).values():
		_declaring.append_array((listed as Array).map(func(i: Variant) -> int: return int(i)) if listed is Array else [])
	for existing in next_blocks.values():
		if existing is Array:
			for bid in existing:
				used[int(bid)] = int(used.get(int(bid), 0)) + 1
	for key in (raw as Dictionary).keys():
		var attacker_id := int(key)
		if not cs.attacker_ids.has(attacker_id):
			r.error = "not an attacker"
			return r
		if _attacker_defender(cs, attacker_id) != action.player_id:
			r.error = "not the defending player"
			return r
		var entry: Variant = (raw as Dictionary)[key]
		var bids: Array = []
		if entry is Array:
			bids = entry
		elif typeof(entry) == TYPE_INT or typeof(entry) == TYPE_FLOAT or str(entry).is_valid_int():
			bids = [int(entry)]
		else:
			r.error = "bad blocker assignment"
			return r
		if bids.is_empty():
			next_blocks.erase(attacker_id)
			continue
		var ordered: Array = []
		for raw_bid in bids:
			var bid := int(raw_bid)
			## "~ can block an additional creature each combat" / "any number of creatures": a blocker may be used more than once.
			if int(used.get(bid, 0)) >= 1 + _extra_blocks(state.objects.get(bid)):
				r.error = "blocker already assigned"
				return r
			if not _can_block(bid, action.player_id, attacker_id):
				r.error = "illegal blocker"
				return r
			used[bid] = int(used.get(bid, 0)) + 1
			ordered.append(bid)
		## "Creatures can't block unless their controller pays {1} for each of those creatures" (Archangel of Tithes while attacking).
		var kept_b: Array = []
		for bid2 in ordered:
			var owed := _block_toll(int(bid2), attacker_id, int(used.get(int(bid2), 0)) > 1)
			var next_bill := _bill_with(block_bill, owed)
			if not owed.is_empty() and not _can_pay_bill(action.player_id, next_bill):
				used[int(bid2)] = int(used.get(int(bid2), 0)) - 1
				continue
			block_bill = next_bill
			kept_b.append(bid2)
		ordered = kept_b
		if ordered.is_empty():
			next_blocks.erase(attacker_id)
			continue
		next_blocks[attacker_id] = ordered
	if (raw as Dictionary).is_empty() and not _player_is_defender(cs, action.player_id):
		r.error = "not the defending player"
		return r
	## Menace (CR 702.110b) and "can't be blocked except by three or more creatures": that many blockers or none.
	for key in next_blocks.keys():
		var group: Variant = next_blocks[key]
		var need := min_blockers(state.objects.get(int(key)))
		if group is Array and not (group as Array).is_empty() and (group as Array).size() < need:
			r.error = "menace needs two blockers" if need == 2 else "needs %d or more blockers" % need
			return r
		if group is Array and (group as Array).size() > 1 and single_blocker_only(state.objects.get(int(key))):
			r.error = "can't be blocked by more than one creature"
			return r
	## "~ can't attack or block alone": a lone blocker must not be it.
	var blocking_total := 0
	var lone_blocker := 0
	var blocking_ids := {}
	for bkey in next_blocks.keys():
		var bgroup: Variant = next_blocks[bkey]
		if bgroup is Array:
			for bb in (bgroup as Array):
				blocking_total += 1
				lone_blocker = int(bb)
				blocking_ids[int(bb)] = true
	if blocking_total == 1 and _printed_alone_rule(state.objects.get(lone_blocker), false):
		r.error = "can't block alone"
		return r
	var room := CombatRules.over_limit(self, "block", blocking_ids.keys(), func(_i: int) -> int: return action.player_id)
	if room > 0:
		r.error = "Too many blockers: a card on the table limits how many creatures can block (%d too many)" % room
		return r
	for few_b in blocking_ids:
		if CombatRules.lonely(self, state.objects.get(int(few_b)), blocking_ids.keys(), "block"):
			r.error = "%s needs other blockers with it (read the card: right-click it)" % (state.objects[int(few_b)].definition as CardDefinition).name
			return r
	## "All creatures able to block ~ do so." (Lure, CR 509.1c): each creature that could block it must, unless it is blocking
	## another attacker with the same requirement (that obeys as many requirements as it can).
	for lure_id in cs.attacker_ids:
		var lure: GameObject = state.objects.get(int(lure_id))
		## (with as many blockers as are allowed, nobody else has to: CR 509.1c)
		if lure == null or not lures_blockers(lure) or room == 0:
			continue
		for able_id in _creature_ids_of(action.player_id):
			if not lures_blockers(lure, state.objects.get(int(able_id))):
				continue
			## (nobody has to pay to block: CR 509.1c)
			if not _can_block(int(able_id), action.player_id, int(lure_id)) or not _block_toll(int(able_id), int(lure_id)).is_empty():
				continue
			var blocking_lure := false
			for lk in next_blocks.keys():
				if (next_blocks[lk] as Array).has(int(able_id)) and lures_blockers(state.objects.get(int(lk)), state.objects.get(int(able_id))):
					blocking_lure = true
			if not blocking_lure:
				r.error = "every creature able to block %s must block it" % (lure.definition as CardDefinition).name
				return r
	## "Target creature blocks ~ this turn if able." (CR 509.1c): if it can block that attacker (or any, for "blocks this turn if
	## able"), it must block one that its requirement names.
	for req_id in _creature_ids_of(action.player_id):
		var want := forced_block(state.objects.get(int(req_id)))
		if want < 0 or (room == 0 and not blocking_ids.has(int(req_id))):
			continue
		var obeys := false
		var could := false
		for fa in cs.attacker_ids:
			if want != 0 and int(fa) != want:
				continue
			if _can_block(int(req_id), action.player_id, int(fa)) and _enough_blockers(int(fa), action.player_id) and _block_toll(int(req_id), int(fa)).is_empty():
				could = true
			if (next_blocks.get(int(fa), []) as Array).has(int(req_id)):
				obeys = true
		if could and not obeys:
			r.error = "%s must block this turn if able" % (state.objects[int(req_id)].definition as CardDefinition).name
			return r
	## "It blocks each attacking creature this turn if able.": every one of them it could
	for all_id in _creature_ids_of(action.player_id):
		if not blocks_each(state.objects.get(int(all_id))) or room == 0:
			continue
		for each_a in cs.attacker_ids:
			if not (next_blocks.get(int(each_a), []) as Array).has(int(all_id)) and _can_block(int(all_id), action.player_id, int(each_a)) \
					and _enough_blockers(int(each_a), action.player_id) and _block_toll(int(all_id), int(each_a)).is_empty():
				r.error = "%s must block each attacking creature it can" % (state.objects[int(all_id)].definition as CardDefinition).name
				return r
	## "~ must be blocked if able": some free creature of the defender has to block it.
	for must_id in cs.attacker_ids:
		var must_obj: GameObject = state.objects.get(int(must_id))
		if must_obj == null or room == 0 or not _enough_blockers(int(must_id), action.player_id):
			continue
		## ("~ must be blocked by two or more creatures if able.": nothing to ask for when there aren't that many)
		var crowd := CombatRules.crowd_wanted(self, must_obj)
		if crowd > 0 and (next_blocks.get(int(must_id), []) as Array).size() < crowd:
			var could := _creature_ids_of(action.player_id).filter(func(i: int) -> bool: return not blocking_ids.has(i) and _can_block(i, action.player_id, int(must_id)) \
				and _block_toll(i, int(must_id)).is_empty())
			if (next_blocks.get(int(must_id), []) as Array).size() + could.size() >= crowd:
				r.error = "%s must be blocked by %d or more creatures if able" % [(must_obj.definition as CardDefinition).name, crowd]
				return r
		## ("~ must be blocked by a Dragon if able": one of those among its blockers, or none free that could)
		var on_it: Array = next_blocks.get(int(must_id), []) as Array
		for who in CombatRules.wanted_blockers(self, must_obj):
			var fits := func(bo: GameObject) -> bool: return bo != null and ((who as Dictionary).is_empty() or Query._matches(bo, must_obj, who))
			if on_it.any(func(bi: Variant) -> bool: return fits.call(state.objects.get(int(bi)))):
				continue
			for free_id in _creature_ids_of(action.player_id):
				if not blocking_ids.has(int(free_id)) and fits.call(state.objects.get(int(free_id))) and _can_block(int(free_id), action.player_id, int(must_id)) \
						and _block_toll(int(free_id), int(must_id)).is_empty():
					r.error = "%s must be blocked if able" % (must_obj.definition as CardDefinition).name
					return r
	_pay_bill(action.player_id, block_bill, "block")
	_declaring = []
	set_blocks(action.player_id, next_blocks)
	r.ok = true
	return r


## These creatures of that player block: attacker -> [blockers].
func set_blocks(pid: int, next_blocks: Dictionary) -> void:
	var cs := state.combat as CombatState
	Bands.share_blocks(self, cs, next_blocks)
	cs.blockers = next_blocks
	cs.blocks_declared = true
	var any_block := false
	for akey in next_blocks.keys():
		var group_v: Variant = next_blocks[akey]
		if group_v is Array:
			for bid in (group_v as Array):
				any_block = true
				if state.objects.get(int(bid)) != null:
					(state.objects[int(bid)] as GameObject).marks["blocked_turn"] = state.turn_number
					(state.objects[int(bid)] as GameObject).marks["met_block"] = state.turn_number
					if state.objects.has(int(akey)):
						(state.objects[int(akey)] as GameObject).marks["got_blocked_turn"] = state.turn_number
						(state.objects[int(akey)] as GameObject).marks["met_block"] = state.turn_number
						state.blocks_this_turn.append({"attacker": state.objects[int(akey)], "blocker": state.objects[int(bid)], "combat": state.combat.get_instance_id()})
				state.log.append(EngineEnums.EventType.BLOCK, pid, {
					blocker_id = int(bid), attacker_id = int(akey),
				})
	if not any_block:
		state.log.append(EngineEnums.EventType.BLOCK, pid, {blocker_id = 0, attacker_id = 0})


## "You choose which creatures block this turn and how those creatures block.", "The attacking player chooses how each creature blocks each
## combat.": the player who does that in this combat, or -1 when the defending player does.
func block_boss() -> int:
	if not (state.combat is CombatState) or (state.combat as CombatState).attacker_ids.is_empty():
		return -1
	var rows := state.block_bosses.filter(func(b: Dictionary) -> bool: return int(b["turn"]) == state.turn_number and int(b["combat"]) in [0, state.combats_this_turn] \
		and not state.players[int(b["pid"])].lost)
	if not rows.is_empty():
		return int(rows.back()["pid"])
	return state.active_player_id if not RuleWords.standing(state, "attacker_sets_blocks").is_empty() else -1


## The player whose creatures block in this combat.
func blocks_defender() -> int:
	if not (state.combat is CombatState) or (state.combat as CombatState).attacker_ids.is_empty():
		return -1
	return defender_of(int((state.combat as CombatState).attacker_ids[0]))


## CR 509.1: with no creature that could block, there is nothing to declare, and the attackers are unblocked right away ("whenever ~ attacks
## and isn't blocked", ninjutsu). `for_sure`: the step is ending and nobody declared anything. True when this decided it.
func settle_blocks(for_sure: bool) -> bool:
	if not (state.combat is CombatState):
		return false
	var cs := state.combat as CombatState
	if cs.blocks_declared or cs.attacker_ids.is_empty():
		return false
	if not for_sure:
		for aid in cs.attacker_ids:
			for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				if can_block_attacker(int(oid), int(aid)):
					return false
	cs.blocks_declared = true
	state.log.append(EngineEnums.EventType.BLOCK, defender_of(int(cs.attacker_ids[0])), {blocker_id = 0, attacker_id = 0})
	return true


## Whether `player_id` has enough creatures able to block that attacker to block it at all (menace needs two).
func _enough_blockers(attacker_id: int, player_id: int) -> bool:
	var atk: GameObject = state.objects.get(attacker_id)
	var need := min_blockers(atk)
	if need <= 1:
		return true
	if single_blocker_only(atk):
		return false
	var able := 0
	for id in _creature_ids_of(player_id):
		if _can_block(int(id), player_id, attacker_id):
			able += 1
	return able >= need


## How many creatures it takes to block this attacker: 2 with menace (CR 702.110b), N for "~ can't be blocked except by N or
## more creatures" (Troll of Khazad-dûm), else 1.
func min_blockers(attacker: GameObject) -> int:
	if attacker == null:
		return 1
	return maxi(2 if has_keyword(attacker, "Menace") else 1, CombatRules.fewest_blockers(self, attacker))


## "It blocks each attacking creature this turn if able." (Blaze of Glory)
func blocks_each(blocker: GameObject) -> bool:
	return blocker != null and int(blocker.marks.get("block_each_turn", -1)) == state.turn_number


## A blocking requirement on this creature this turn: the attacker it must block, 0 for "blocks this turn if able" or "blocks each
## combat if able" (any attacker), -1 for none.
func forced_block(blocker: GameObject) -> int:
	if blocker == null:
		return -1
	if int(blocker.marks.get("must_block_turn", -1)) == state.turn_number \
			and (not blocker.marks.has("must_block_in") or (state.combat is CombatState and int(blocker.marks["must_block_in"]) == (state.combat as CombatState).get_instance_id())):
		return int(blocker.marks.get("must_block_id", 0))
	return 0 if CombatRules.must(self, blocker, "block") else -1


## "All creatures able to block ~ do so." (Lure-style, CR 509.1c), its own rule or one given to it, or an effect for this turn.
## `blocker`: also when the rule is only about some creatures ("All Walls able to block ~ do so.") and that is one of them.
func lures_blockers(attacker: GameObject, blocker: GameObject = null) -> bool:
	## ("all creatures your opponents control able to block that creature this turn do so": not the ones of whoever said it)
	if attacker != null and int(attacker.marks.get("foes lure turn", -1)) == state.turn_number and (blocker == null or blocker.controller_id != int(attacker.marks.get("foes lure turn by", -1))):
		return true
	return attacker != null and (int(attacker.marks.get("lure turn", -1)) == state.turn_number or CombatRules.on(self, attacker).any(func(r: Dictionary) -> bool:
		return r.has("lure") or (r.has("lure_by") and (blocker == null or Query._matches(blocker, attacker, r["lure_by"])))))


## "~ can't be blocked by more than one creature.", its own rule or one given to it (Challenger Troll, an Equipment).
func single_blocker_only(attacker: GameObject) -> bool:
	return attacker != null and CombatRules.has(self, attacker, "one_blocker")


## A coin flip of player `pid` (CR 705): true if they win it. "If you would flip a coin, instead flip two coins and ignore one." (Krark's
## Thumb): the losing one is ignored if there's a winning one. `sure`: the flips it belongs to are won already (coins_are_won).
func flip_coin(pid: int, sure: bool = false) -> bool:
	var tries := 1
	for pair in RuleWords.standing(state, "two_coins"):
		if (pair[0] as GameObject).controller_id == pid:
			tries *= 2
	var won := false
	for _i in mini(tries, 64):
		won = state.rng.randi_range(0, 1) == 1 or won
	return won or sure


## "The first time you flip one or more coins each turn, those coins come up heads and you win those flips." (Edgar, King of Figaro): ask
## before each group of flips; it also notes that there was one.
func coins_are_won(pid: int) -> bool:
	var first := int(state.players[pid].turn_facts.get("coins", 0)) == 0
	note_fact(pid, "coins")
	Events.did(self, pid, "by_chance")
	return first and RuleWords.standing(state, "first_coins_won").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid)


## "Players can't pay life or sacrifice creatures to cast spells or activate abilities." (Angel of Jubilation, Yasharn, Karn's Sylex): whether
## `pid` can't pay life for one now, or can't sacrifice `obj` for one. (`is_mana`: it's for a mana ability)
func cant_pay_with(what: String, obj: GameObject = null, is_mana: bool = false) -> bool:
	return RuleWords.standing(state, "no_pay").any(func(p: Array) -> bool:
		var rule: Dictionary = p[1]["no_pay"]
		if is_mana and bool(rule.get("mana_ok", false)):
			return false
		return bool(rule.get("life", false)) if what == "life" else (rule.has("sac") and obj != null and Query._matches(obj, p[0], rule["sac"])))


## "Creatures dealt damage by ~ this turn can't be regenerated this turn." (Bone Shaman's ability, once activated)
func _hit_for_good(obj: GameObject) -> bool:
	return int(obj.marks.get("damaged_by_turn", -1)) == state.turn_number and (obj.marks.get("damaged_by", {}) as Dictionary).keys().any(func(id: Variant) -> bool:
		return state.objects.has(int(id)) and int((state.objects[int(id)] as GameObject).marks.get("hits_stay", -1)) == state.turn_number)


## "Triggered abilities you control can't cause you to sacrifice or exile creature tokens you control."
func kept_token(obj: GameObject) -> bool:
	if not obj.is_token or state.acting.is_empty():
		return false
	var by := state.acting.back() as StackEntry
	return by.kind == StackEntry.Kind.TRIGGERED and by.controller_id == obj.controller_id and RuleWords.standing(state, "tokens_kept").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id == obj.controller_id and Query._matches(obj, p[0], p[1]["tokens_kept"]))


func can_be_sacrificed(obj: GameObject) -> bool:
	if obj == null or CombatRules.has(self, obj, "no_sacrifice") or kept_token(obj):
		return false
	return state.forced_by < 0 or state.forced_by == obj.controller_id or not RuleWords.standing(state, "no_forced_sac").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id == obj.controller_id)


## How many times each turn its loyalty abilities can be activated (CR 606.3: once), "... twice each turn rather than only once."
func _loyalty_acts(obj: GameObject) -> int:
	## ("you may activate loyalty abilities of ~ twice this turn rather than only once")
	var most := 2 if int(obj.marks.get("loyalty_twice", -1)) == state.turn_number else 1
	for p in RuleWords.standing(state, "loyalty_acts"):
		if Query._matches(obj, p[0], p[1]["loyalty_acts"]["query"]):
			most = maxi(most, int(p[1]["loyalty_acts"]["n"]))
	## ("activate one of its loyalty abilities once this turn as though none of its loyalty abilities have been activated this turn")
	var more: Array = obj.marks.get("loyalty_more", [-1, 0])
	return most + (int(more[1]) if int(more[0]) == state.turn_number else 0)


## How much life a player loses who would lose `n` ("If an opponent would lose life during your turn, they lose twice that much life instead.").
func life_to_lose(pid: int, n: int) -> int:
	var much := n
	if n > 0 and state.zones != null and state.layers != null:
		for p in RuleWords.standing(state, "foes_lose_double"):
			if (p[0] as GameObject).controller_id != pid and (p[0] as GameObject).controller_id == state.active_player_id:
				much *= 2
		## "If enchanted player would lose life, they lose twice that much life instead." (Selenia's Curse)
		for curse in RuleWords.standing(state, "host_loses_double"):
			if TargetingManager.decode_player((curse[0] as GameObject).attached_to) == pid:
				much *= 2
	return much


## How many cards a player mills who would mill `n` (CR 616.1: the player milling picks the order, so what adds comes last).
func cards_to_mill(pid: int, n: int) -> int:
	if n <= 0:
		return n
	var by := 1
	var more := 0
	for p in RuleWords.standing(state, "mill_more"):
		if (p[0] as GameObject).controller_id != pid:
			by *= int(p[1]["mill_more"]["mult"])
			more += int(p[1]["mill_more"]["add"])
	return n * by + more


## The Clue, Food and Treasure tokens created instead of one of `kind` (Academy Manufactor), each such rule once.
func token_kinds(pid: int, kind: String) -> Array:
	var out: Array = [kind]
	for p in RuleWords.standing(state, "token_set"):
		if (p[0] as GameObject).controller_id != pid:
			continue
		var next: Array = []
		for k in out:
			if (p[1]["token_set"]["of"] as Array).has(k):
				next.append_array(p[1]["token_set"]["make"])
			else:
				next.append(k)
		out = next
	return out


## "If one or more tokens would be created under your control, those tokens plus that many 1/1 green Squirrel creature tokens are created instead."
## (Chatterfang): what comes with `n` tokens like `made`. The ones that add a single token go first, so "that many" counts those too (CR 616.1: that
## player orders them); each new token may be doubled in turn. Static `tokens_too` {"of": query on the token, "each": bool, "token" | "spec"}.
func tokens_too(pid: int, made: CardDefinition, n: int) -> Array:
	var out: Array = []
	if n <= 0 or made == null or state.zones == null:
		return out
	var count := n
	var many: Array = []
	for p in RuleWords.standing(state, "tokens_too"):
		var rule: Dictionary = p[1]["tokens_too"]
		if (p[0] as GameObject).controller_id != pid or not _token_like(made, rule.get("of", {})):
			continue
		if bool(rule.get("each", false)):
			many.append(rule)
			continue
		count += 1
		var one := _token_def(rule)
		for _i in tokens_to_create(pid, one.is_creature(), 1):
			out.append(one)
	for rule2 in many:
		var other := _token_def(rule2)
		for _j in tokens_to_create(pid, other.is_creature(), count):
			out.append(other)
		count *= 2
	return out


func _token_def(rule: Dictionary) -> CardDefinition:
	return TokenCatalog.new().definition_for(str(rule["token"])) if rule.has("token") else TokenCatalog.new().from_spec(rule["spec"])


## "If one or more creature tokens would be created under your control, that many 4/4 white Angel creature tokens with flying and vigilance are
## created instead." (Divine Visitation): what a token comes into being as; each of those rules applies once (CR 614.5). Static `tokens_into`.
func tokens_become(pid: int, made: CardDefinition) -> CardDefinition:
	var rules := RuleWords.standing(state, "tokens_into").filter(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid)
	var now := made
	var changed := true
	while changed:
		changed = false
		for i in rules.size():
			var rule: Dictionary = rules[i][1]["tokens_into"]
			if _token_like(now, rule.get("of", {})):
				now = _token_def(rule)
				rules.remove_at(i)
				changed = true
				break
	return now


func _token_like(def: CardDefinition, of: Dictionary) -> bool:
	return (not of.has("type") or def.type_line.to_lower().get_slice("—", 0).contains(str(of["type"]))) \
		and (not of.has("subtype") or Array(def.type_line.get_slice("—", 1).strip_edges().split(" ")).has(str(of["subtype"])))


## Whether something keeps that player's life total from going up ("life") or down ("less life"), or counters of that kind off them (PlayerWards).
func caught_at_zero(pid: int, v: int) -> int:
	return AbilityExecutor.DipperEffects.MerlinEffects.caught(self, pid, v) if state.zones != null and state.layers != null else v


func player_held(pid: int, what: String) -> bool:
	if state.zones == null or state.layers == null:
		return false
	match what:
		"life":
			return not PlayerWards.can_gain(self, pid)
		"less life":
			return not PlayerWards.can_lose(self, pid)
	return not PlayerWards.can_get(self, pid, what)


## Paying life is losing it (CR 119.4): what watches for lost life sees it.
## "Attacking doesn't cause creatures you control to tap this combat if ~ is untapped." (TernEffects CALM: that permanent remembers the combat)
func _calm(pid: int) -> bool:
	for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
		var o: GameObject = state.objects.get(oid)
		if o != null and not o.tapped and o.marks.get("calm", []) == [pid, state.turn_number, state.combats_this_turn]:
			return true
	return false


func pay_life(pid: int, n: int) -> void:
	if n > 0:
		## "If you would pay life while your library has at least that many cards in it, exile that many cards from the top of your library instead."
		var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		if lib != null and lib.object_ids.size() >= n and RuleWords.standing(state, "life_from_library").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
			for id in lib.object_ids.slice(0, n):
				state.zones.move(int(id), EngineEnums.ZoneId.EXILE, pid)
			return
		var lost := life_to_lose(pid, n)
		state.players[pid].life -= lost
		state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {to_player = pid, amount = lost, gain = false})
		Events.tell(self, "EV_PAID_LIFE", {"player": pid, "n": n})


## A card went somewhere else instead of to a graveyard: what comes with that (InsteadRules).
func _after_instead(hit: Dictionary, was: GameObject, card: GameObject, last_known: Dictionary) -> void:
	InsteadRules.afterwards(self, hit, was, card, int(last_known.get("power", 0)))


## Something puts `obj` onto the battlefield tapped (unless it enters untapped anyway: "Lands you control enter untapped.").
func land_tapped(obj: GameObject) -> void:
	if obj != null and not obj.marks.has("entered untapped"):
		obj.tapped = true


func can_untap(obj: GameObject) -> bool:
	return obj != null and not CombatRules.has(self, obj, "no_untap")


## Untaps a permanent, unless something says it can't become untapped. Every untapping goes through here.
func untap(obj: GameObject) -> void:
	if obj != null and obj.tapped and can_untap(obj):
		obj.tapped = false


## The player an attacker is attacking, or -1.
func defender_of(attacker_id: int) -> int:
	if not (state.combat is CombatState):
		return -1
	return _attacker_defender(state.combat as CombatState, attacker_id)


## Whether blocker_id could legally block attacker_id right now (untapped creature of the
## defending player, flying/reach). Menace is checked on the whole declaration, not here.
func can_block_attacker(blocker_id: int, attacker_id: int) -> bool:
	var defender := defender_of(attacker_id)
	if defender < 0:
		return false
	return _can_block(blocker_id, defender, attacker_id)


## Like can_block_attacker, for an attacker that hasn't been declared yet.
func can_block_as(blocker_id: int, defender_id: int, attacker_id: int) -> bool:
	return _can_block(blocker_id, defender_id, attacker_id)


func power_of(obj: GameObject) -> int:
	return _power_of(obj)


func _player_is_defender(cs: CombatState, player_id: int) -> bool:
	if cs.defending_player_id == player_id:
		return true
	for v in cs.defenders.values():
		if int(v) == player_id:
			return true
	return false


func _attacker_defender(cs: CombatState, attacker_id: int) -> int:
	if cs.defenders.has(attacker_id):
		var chosen := int(cs.defenders[attacker_id])
		if _is_legal_defender(state.active_player_id, chosen):
			return chosen
	if _is_legal_defender(state.active_player_id, cs.defending_player_id):
		return cs.defending_player_id
	var fallback := _default_defender(state.active_player_id)
	if fallback >= 0:
		cs.defending_player_id = fallback
	return fallback


func _can_block(object_id: int, defender_id: int, attacker_id: int = -1) -> bool:
	var obj: GameObject = state.objects.get(object_id)
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return false
	if obj.controller_id != defender_id or (obj.tapped and not CombatRules.has(self, obj, "block_tapped")):
		return false
	if not _is_creature_now(obj):
		return false
	if layers != null and layers.combat_restricted(state, obj):
		return false
	## "Target creature can't block this turn", "~ can't block.": rules it has or was given; decayed (CR 702.147a) can't block either.
	var its_rules := CombatRules.on(self, obj)
	if has_keyword(obj, "Decayed") or its_rules.any(func(ru: Dictionary) -> bool: return ru.has("cant_block")):
		return false
	## "Target creature can't block ~ this turn." (Shrewd Hatchling): only that attacker.
	if attacker_id > 0 and int(obj.marks.get("cant_block_turn", -1)) == state.turn_number and (obj.marks.get("cant_block_ids", []) as Array).has(attacker_id):
		return false
	var attacker: GameObject = state.objects.get(attacker_id) if attacker_id >= 0 else null
	if attacker == null:
		return true
	## "Creatures in the sector of your choice can't be blocked this turn except by creatures in the same sector." (CR 702.158)
	if (int(attacker.marks.get("blocked only by its sector", -1)) == state.turn_number or int(state.turn_marks.get("sector_blocks", -1)) == state.turn_number) \
			and obj.sector != attacker.sector:
		return false
	## "That creature can't be blocked this combat except by creatures with flying and creatures in a pile with the chosen label." (Raging River)
	if attacker.marks.has("banks") and CostManager.AbilityCosts.Siskin.across(self, attacker, obj):
		return false
	## Protection (CR 702.16f): it can't be blocked by creatures of a color it has protection from.
	if protected_from(attacker, obj):
		return false
	## Flying (CR 702.9b): only creatures with flying or reach can block it.
	if has_keyword(attacker, "Flying") and not (has_keyword(obj, "Flying") or has_keyword(obj, "Reach")) \
			and not its_rules.any(func(ru: Dictionary) -> bool: return ru.has("reach_for") and Query._matches(attacker, obj, ru["reach_for"])):
		return false
	var bdef: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	var adef: CardDefinition = attacker.definition as CardDefinition if attacker.definition is CardDefinition else null
	if bdef != null and adef != null:
		var blocker_artifact := bdef.type_line.contains("Artifact")
		## Fear (CR 702.36): only artifact and/or black creatures can block it.
		if has_keyword(attacker, "Fear") and not (blocker_artifact or obj.colors_now().has("B")):
			return false
		## Intimidate (CR 702.13): only artifact creatures and creatures sharing a color can block it.
		if has_keyword(attacker, "Intimidate") and not blocker_artifact:
			var shares := false
			for c in attacker.colors_now():
				if obj.colors_now().has(c):
					shares = true
			if not shares:
				return false
	## "~ can't be blocked except by Walls", "~ can't block creatures with power 2 or greater", "~ can block only creatures with
	## flying", from either side: printed on it or given to it (CR 509.1b).
	if not CombatRules.block_ok(self, attacker, CombatRules.on(self, attacker), obj, its_rules):
		return false
	## "~ can't block or be blocked by non-Spirit creatures.": from either side.
	if _block_limited(obj, attacker) or _block_limited(attacker, obj):
		return false
	## "Creatures with power less than ~'s power can't block it." (Wandering Wolf)
	if adef != null and _printed_line(attacker, "creatures with power less than ~'s power can't block it") and power_of(obj) < power_of(attacker):
		return false
	var despite := its_rules.map(func(ru: Dictionary) -> String: return str(ru.get("blocks_despite", "")))
	var walks := landwalks_of(attacker)
	var walk_off := CombatRules.on(self, attacker).map(func(ru: Dictionary) -> String: return str(ru.get("walk_off", ""))) if not walks.is_empty() else []
	for lw in walks:
		if _controls_land_kind(defender_id, str(lw)) and not despite.has("landwalk") and not walk_off.has("land") and not walk_off.has(str(lw)):
			return false
	## Shadow (CR 702.28) and horsemanship (CR 702.31): only blocked by, and only block, creatures that have it.
	for kw in ["Shadow", "Horsemanship"]:
		if has_keyword(attacker, kw) != has_keyword(obj, kw) and not (kw == "Shadow" and despite.has("shadow") and has_keyword(attacker, kw)):
			return false
	## "Juggernauts you control can't be blocked by Walls" (Graaz): a static of another permanent.
	if not _static_block_allows(attacker, obj):
		return false

	## Skulk (CR 702.118): can't be blocked by creatures with greater power.
	if has_keyword(attacker, "Skulk") and power_of(obj) > power_of(attacker):
		return false
	return true


## The combat damage a creature assigns: its power, or its toughness under "Each creature [you control] assigns combat damage
## equal to its toughness rather than its power." (Doran, the Siege Tower; CR 510.1a)
func _combat_amount(obj: GameObject) -> int:
	if CombatRules.has(self, obj, "no_damage"):
		return 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for sid in bf.sources():
			var src: GameObject = state.objects.get(sid)
			if src == null or not (src.definition is CardDefinition) or not (src.definition as CardDefinition).oracle_text.contains("rather than its power"):
				continue
			if layers != null and layers.loses_abilities(state, src):
				continue
			for ab in (src.definition as CardDefinition).abilities:
				if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).speaks(src, "damage_by_toughness") \
						and Query._matches(obj, src, (ab as Ability).static_spec["damage_by_toughness"] as Dictionary):
					## Ghalta the Immovable: only creatures whose toughness is greater than their power.
					if bool((ab as Ability).static_spec.get("toughness_gt_power", false)) and _toughness_of(obj) <= _power_of(obj):
						continue
					return _toughness_of(obj)
	if CombatRules.has(self, obj, "by_toughness"):
		return _toughness_of(obj)
	## "If ~'s power is negative, he assigns combat damage as though his power were positive." (Loot, the Anomaly)
	var hits := _power_of(obj)
	return -hits if hits < 0 and RuleWords.standing(state, "strikes_below_zero").any(func(p: Array) -> bool: return p[0] == obj) else hits


func _power_of(obj: GameObject) -> int:
	if layers != null:
		return layers.power(state, obj)
	if obj.definition is CardDefinition and (obj.definition as CardDefinition).power.is_valid_int():
		return int((obj.definition as CardDefinition).power)
	return 0


func _toughness_of(obj: GameObject) -> int:
	if layers != null:
		return int(layers.snapshot(state, obj).get("toughness", 0))
	if obj.definition is CardDefinition and (obj.definition as CardDefinition).toughness.is_valid_int():
		return int((obj.definition as CardDefinition).toughness)
	return 0


func _is_legal_defender(attacking_player_id: int, defender_id: int) -> bool:
	if defender_id < 0 or defender_id == attacking_player_id:
		return false
	for p in state.players:
		if p.player_id == defender_id:
			return not p.lost
	return false


func _default_defender(attacking_player_id: int) -> int:
	var n := state.players.size()
	if n <= 0:
		return -1
	for step in range(1, n):
		var candidate := (attacking_player_id + step) % n
		if _is_legal_defender(attacking_player_id, candidate):
			return candidate
	return -1


func _auto_finish_payment(player_id: int) -> bool:
	if _payment == null:
		return true
	var cold_pool: ManaPool = mana.pool(player_id)
	if cold_pool != null:
		cold_pool.spend_snow = _counts_snow()
		cold_pool.spread = _counts_colors()
		cold_pool.only = _only_mana_from()
	var guard := 0
	while not _payment.is_zero() and guard < 24:
		guard += 1
		var pool: ManaPool = mana.pool(player_id)
		if pool != null and pool.can_pay(_payment):
			pool.pay(_payment)
			_payment = ManaCost.new()
			return true
		var pick: GameAction = _pick_auto_mana(player_id)
		if pick == null:
			break
		var tap_r := _submit_activate_mana(pick)
		if not tap_r.ok:
			break
	var pool2: ManaPool = mana.pool(player_id)
	if pool2 != null and _payment != null and pool2.can_pay(_payment):
		pool2.pay(_payment)
		_payment = ManaCost.new()
		return true
	return _payment != null and _payment.is_zero()


## True when the spell being paid for looks at how much {S} was spent on it (Graven Lore): snow mana is then used first, not last.
func _counts_snow() -> bool:
	var spell: GameObject = state.objects.get(_cast_source) if not _act_paying else null
	return spell != null and spell.definition is CardDefinition and (spell.definition as CardDefinition).oracle_text.contains("{S} ") \
			and (spell.definition as CardDefinition).oracle_text.contains(" spent to cast ")


static var _color_texts := {}


## True when the spell or ability being paid for looks at how many colors of mana were spent on it (converge, sunburst): automatic payment
## then uses as many colors as it can.
func _counts_colors() -> bool:
	var src: GameObject = state.objects.get(_cast_source)
	if _payment == null or src == null or not (src.definition is CardDefinition):
		return false
	var text := (src.definition as CardDefinition).oracle_text
	if not _color_texts.has(text):
		_color_texts[text] = RegEx.create_from_string("(?i)\\bcolors? of mana (?:was |were )?spent|\\bsunburst\\b").search(text) != null
	return _color_texts[text] or (not _act_paying and has_keyword(src, "Sunburst"))


## The colors (w, u, b, r, g) this mana could be.
func _colors_of(raw: ManaCost, player_id: int) -> Array:
	var out: Array = ["w", "u", "b", "r", "g"].filter(func(k: String) -> bool: return int(raw.get(k)) > 0)
	for opt in raw.choices:
		for c in opt:
			for one in (commander_identity(player_id) if str(c) == "CI" else [c]):
				var k := str(one).to_lower()
				if k in ["w", "u", "b", "r", "g"] and not out.has(k):
					out.append(k)
	return out


## What made some mana, for ManaPool.origins: {src: object id, kinds: the words of its type line now}.
func mana_maker(obj: GameObject) -> Dictionary:
	if obj == null or not (obj.definition is CardDefinition):
		return {"src": 0, "kinds": []}
	var said := str(layers.snapshot(state, obj).get("type_line", "")) if layers != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD else (obj.definition as CardDefinition).type_line
	return {"src": obj.object_id, "kinds": Array(said.to_lower().replace("—", " ").split(" ", false))}


static var _asked_texts := {}


## What the spell or ability being paid for, or a permanent of the player paying, looks for in the mana spent: "treasure" ("if mana from a Treasure
## was spent to cast it"), or the permanent's id ("using mana produced by ~").
func _mana_asked(pid: int) -> Array:
	var out: Array = []
	var asking: Array = [_cast_source]
	asking.append_array(state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).sources())
	for oid in asking:
		var o: GameObject = state.objects.get(int(oid))
		if o == null or not (o.definition is CardDefinition) or (o.zone == EngineEnums.ZoneId.BATTLEFIELD and o.controller_id != pid):
			continue
		var text := (o.definition as CardDefinition).oracle_text
		if not _asked_texts.has(text):
			_asked_texts[text] = OracleIr.FarWords.mana_asked(text) if text.contains("mana from") or text.contains("mana produced by") else []
		for kind in _asked_texts[text]:
			out.append(o.object_id if str(kind) == "~" else str(kind))
	return out


## A snow permanent or spell: its mana can pay for {S} (CR 107.4h).
func is_snow(obj: GameObject) -> bool:
	return obj != null and obj.definition is CardDefinition and Query._matches(obj, obj, {"snow": true})


## Whether using this mana ability costs nothing but tapping it, and does nothing else.
func _taps_only(ga: GameAction) -> bool:
	var ab := _ability_on(state.objects.get(ga.object_id), ga.ability_id)
	return ab != null and ab.costs.all(func(c: Variant) -> bool: return c is AbilityCost and (c as AbilityCost).kind == &"TAP") \
		and ab.effects.all(func(f: Variant) -> bool: return f is AbilityEffect and (f as AbilityEffect).kind == &"ADD_MANA")


## Of the ways one source makes mana ([mana, taps only], ...), the one that does whatever each of the others would: "{T}: Add {G}{G}." next to
## "{T}: Add {G}.". -1 when there is none ("{T}: Add {R}." next to "{T}: Add {C}{C}.") or only one.
func _best_way(ways: Array, identity: Array) -> int:
	if ways.size() < 2:
		return -1
	for i in ways.size():
		if not bool(ways[i][1]):
			continue
		var all := true
		for k in ways.size():
			if k != i and not _way_covers(ways[i][0], ways[k][0], identity):
				all = false
				break
		if all:
			return i
	return -1


func _way_covers(big: ManaCost, small: ManaCost, identity: Array) -> bool:
	var want := _slots_of(small, identity)
	if want.size() > 1 and (big.has_meta("one_color") or big.differ):
		return false
	return _slots_cover(_slots_of(big, identity), want)


func _slots_cover(have: Array, want: Array) -> bool:
	if want.is_empty():
		return true
	if have.size() < want.size():
		return false
	var tried: Array = []
	for i in have.size():
		if tried.has(have[i]):
			continue
		tried.append(have[i])
		if (want[0] as Array).all(func(c: Variant) -> bool: return (have[i] as Array).has(c)):
			var rest := have.duplicate()
			rest.remove_at(i)
			if _slots_cover(rest, want.slice(1)):
				return true
	return false


func _pick_auto_mana(player_id: int) -> GameAction:
	var acts: Array = _legal_mana_abilities(player_id)
	## (what only has to be tapped before what costs life, counters or itself, or does something else besides)
	var plain_acts := acts.filter(func(g: GameAction) -> bool: return _taps_only(g))
	acts = plain_acts + acts.filter(func(g: GameAction) -> bool: return not plain_acts.has(g))
	## (other people's lands first: Piracy)
	if not state.pirates.is_empty():
		var theirs := acts.filter(func(g: GameAction) -> bool: return taps_foreign(state.objects.get(g.object_id), player_id))
		acts = theirs + acts.filter(func(g: GameAction) -> bool: return not theirs.has(g))
	## (a source that can make {G} or {G}{G} makes the most it can)
	var by_source := {}
	for ga0 in acts:
		(by_source.get_or_add((ga0 as GameAction).object_id, []) as Array).append(ga0)
	for src_id in by_source:
		var mine: Array = (by_source[src_id] as Array).filter(func(g: GameAction) -> bool: return not _consumes_cards(g.object_id, g.ability_id))
		if mine.size() < 2:
			continue
		var ways: Array = mine.map(func(g: GameAction) -> Array: return [_produced_mana(g.object_id, g.ability_id, false), _taps_only(g)])
		if ways.any(func(w: Array) -> bool: return w[0] == null):
			continue
		var best := _best_way(ways, commander_identity(player_id))
		if best >= 0:
			acts = acts.filter(func(g: GameAction) -> bool: return g == mine[best] or not mine.has(g))
	## (snow mana is kept for last, for {S}, unless the spell counts it)
	var cold := {}
	for sa in acts:
		if is_snow(state.objects.get((sa as GameAction).object_id)):
			cold[(sa as GameAction).object_id] = true
	if not cold.is_empty():
		var warm := acts.filter(func(sb: GameAction) -> bool: return not cold.has(sb.object_id))
		var snows := acts.filter(func(sc: GameAction) -> bool: return cold.has(sc.object_id))
		acts = snows + warm if _payment.snow == 0 and _counts_snow() else warm + snows
	## Colors still missing once what is already floating in the pool is counted.
	var pool: ManaPool = mana.pool(player_id)
	## (mana from what the spell asks about before other mana)
	if pool != null and not pool.wanted.is_empty():
		var asked_for := acts.filter(func(wa: GameAction) -> bool:
			var maker := mana_maker(state.objects.get(wa.object_id))
			return pool.wanted.any(func(k: Variant) -> bool: return (k is int and int(k) == wa.object_id) or (maker["kinds"] as Array).has(k)))
		if not asked_for.is_empty():
			acts = asked_for + acts.filter(func(wo: GameAction) -> bool: return not asked_for.has(wo))
	var turned: Array = TapMana.all_rules(self).filter(func(tr: Array) -> bool: return ["hue", "pale", "instead"].any(func(w: String) -> bool: return (tr[1] as Dictionary).has(w)))
	var need := {}
	for k in ["w", "u", "b", "r", "g", "colorless"]:
		need[k] = maxi(0, int(_payment.get(k)) - (pool.usable(k) if pool != null else 0))
	## Colored needs first, then generic; in each, sources that always make the same mana go first, so a
	## flexible source (any color, a dual land) is still free for whatever color is left over.
	for for_generic in [false, true]:
		if for_generic and _payment.snow > 0 and _payment.snow > (pool.snow_left(_payment) if pool != null else 0):
			for easy in [true, false]:
				for sn in acts:
					var sg := sn as GameAction
					if not cold.has(sg.object_id) or _consumes_cards(sg.object_id, sg.ability_id):
						continue
					var sraw := _produced_mana(sg.object_id, sg.ability_id, false)
					if sraw != null and sraw.cmc() > 0 and sraw.choices.is_empty() == easy:
						return sg
		if for_generic and _payment.generic <= 0:
			break
		## Mana that makes the spell uncounterable (Cavern of Souls) goes into the generic part before any other.
		if for_generic:
			for ra in acts:
				if _shields_spell(ra as GameAction):
					return ra
			## (a color that isn't there yet, for converge: from what makes only that color first)
			if pool != null and _counts_colors():
				for flexible_c in [false, true]:
					for ca in acts:
						var cg := ca as GameAction
						if _consumes_cards(cg.object_id, cg.ability_id):
							continue
						var craw := _produced_mana(cg.object_id, cg.ability_id, false)
						if craw != null and craw.choices.is_empty() != flexible_c and _colors_of(craw, player_id).any(func(k: String) -> bool: return int(pool.get(k)) == 0):
							return cg
		## (with {S} in the cost, colored mana comes from other sources where it can: [flexible, from snow])
		for pass_of in ([[false, false], [true, false], [false, true], [true, true]] if _payment.snow > 0 and not cold.is_empty() else [[false, null], [true, null]]):
			var flexible: bool = pass_of[0]
			for a in acts:
				var ga := a as GameAction
				if pass_of[1] != null and cold.has(ga.object_id) != bool(pass_of[1]):
					continue
				## Automatic payment never spends other cards: "Sacrifice a creature: Add {C}{C}" is the player's call (the table
				## offers it in the card's menu).
				if _consumes_cards(ga.object_id, ga.ability_id):
					continue
				var raw := _produced_mana(ga.object_id, ga.ability_id, false)
				if raw == null or raw.choices.is_empty() == flexible:
					continue
				var produced := _produced_mana(ga.object_id, ga.ability_id, true)
				if produced == null:
					continue
				## (what comes out under Hall of Gemstone, Contamination or False Dawn, not what the land says)
				var made_ab := _ability_on(state.objects.get(ga.object_id), ga.ability_id)
				if not turned.is_empty() and made_ab != null and made_ab.has_tap_cost():
					produced = TapMana.replaced(self, TapMana._that_apply(self, turned, state.objects.get(ga.object_id), player_id), player_id, produced, 1)[0]
				if for_generic:
					if produced.cmc() > 0:
						return a
					continue
				for k in ["w", "u", "b", "r", "g", "colorless"]:
					if int(need[k]) > 0 and int(produced.get(k)) > 0:
						return a
	return null


## True when the mana this ability makes would keep the spell being paid for from being countered ("... and that spell can't be countered").
func _shields_spell(ga: GameAction) -> bool:
	var obj: GameObject = state.objects.get(ga.object_id)
	var spell: GameObject = state.objects.get(_cast_source)
	var ab: Ability = _ability_on(obj, ga.ability_id) if obj != null else null
	if ab == null or spell == null or _act_paying or _consumes_cards(ga.object_id, ga.ability_id):
		return false
	var q: Variant = _spend_only_of(ab).get("uncounterable")
	if q == null or q is bool and not bool(q):
		return false
	return q is bool or Query._matches(spell, obj, q as Dictionary)


## True when the ability's costs take other cards: sacrifice another permanent, return one to hand, discard.
func _consumes_cards(object_id: int, ability_id: StringName) -> bool:
	var obj: GameObject = state.objects.get(object_id)
	var ab: Ability = _ability_on(obj, ability_id) if obj != null else null
	if ab == null:
		return false
	## ("Until end of turn, any time you could activate a mana ability, you may pay 1 life": only when they say so)
	if obj.zone == EngineEnums.ZoneId.COMMAND:
		return true
	for c in ab.costs:
		if c is AbilityCost and (c as AbilityCost).kind in [&"SACRIFICE", &"RETURN_OWN", &"DISCARD", &"PART"]:
			return true
	return ab.effects.any(func(fx: Variant) -> bool: return fx is AbilityEffect and ((fx as AbilityEffect).kind in [&"DELAY", &"LATER", &"TRANSFORM", &"WATCH", &"NEXT_SPELL_COPY"] \
		## (a depletion land goes once it's used up, which is what it's for)
		or ((fx as AbilityEffect).kind == &"SACRIFICE" and not _has_cost_kind(ab, &"REMOVE_COUNTER"))))


## How much mana one effect of a mana ability of `obj` makes now: [the mana, how many times that same mana]. `entry` knows what was paid.
func _mana_amounts(obj: GameObject, fx: AbilityEffect, entry: StackEntry) -> Array:
	var mana_text := str(fx.params.get("mana", ""))
	if mana_text.begins_with("{PAID_"):
		mana_text = AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.paid_mana(self, entry, mana_text)
	## "Add X mana ..., where X is the number of soul counters on ~" (Seance Board).
	var per_counter := str(fx.params.get("per_counter", ""))
	if per_counter != "":
		mana_text = mana_text.repeat(int(obj.counters.get(per_counter, 0)))
	## "Add {R} for each tapped land your opponents control": one mana for each permanent the query matches.
	var per_query: Variant = fx.params.get("per_query")
	if per_query is Dictionary:
		mana_text = mana_text.repeat(Query.count_objects(state, obj, per_query))
	## "Add an amount of {G} equal to ~'s power." (its power as the ability resolves)
	if bool(fx.params.get("per_power", false)):
		mana_text = mana_text.repeat(maxi(0, power_of(obj)))
	if fx.params.has("times"):
		mana_text = mana_text.repeat(maxi(0, executor._value(self, entry, obj, fx.params["times"])))
	## "Add two mana of any one color." (one color chosen, then that much of it); "Add X mana of any one color, where X is ~'s power."
	var same: Variant = fx.params.get("same_times", 1)
	if not (same is Dictionary):
		return [mana_text, int(same)]
	match str((same as Dictionary).get("expr", "")):
		"SELF_POWER":
			return [mana_text, maxi(0, power_of(obj))]
		"SELF_TOUGHNESS":
			return [mana_text, maxi(0, toughness_of(obj))]
		## Slobad: "Add an amount of {R} equal to the sacrificed artifact's mana value." (the cost just paid marked it)
		"SACRIFICED_MV":
			return [mana_text, int(obj.marks.get("sac_mv", 0))]
		"SELF_COUNTERS" when str((same as Dictionary).get("name", "")) != "*" and not (same as Dictionary).has("obj"):
			return [mana_text, int(obj.counters.get(str((same as Dictionary).get("name", "")), 0))]
		"PARTY":
			return [mana_text, party_size(obj.controller_id)]
	return [mana_text, maxi(0, executor._value(self, entry, obj, same))]


## The names of what could make more mana at the price of a card or permanent: automatic payment leaves those alone.
func costly_mana(player_id: int) -> PackedStringArray:
	var out := PackedStringArray()
	for a in _legal_mana_abilities(player_id):
		var ga := a as GameAction
		var o: GameObject = state.objects.get(ga.object_id)
		if o != null and _consumes_cards(ga.object_id, ga.ability_id) and not out.has((o.definition as CardDefinition).name):
			out.append((o.definition as CardDefinition).name)
	return out


## "{T}: Add {C}. If you control an Urza's Mine and an Urza's Tower, add {C}{C} instead.": which of the two happens now.
func mana_effect_happens(obj: GameObject, fx: AbilityEffect) -> bool:
	return not (fx.params.get("if_cond") is Dictionary) or layers == null or layers.condition_met(state, obj, fx.params["if_cond"])


## What a mana ability makes. With `resolve` the "any color" choices are turned into real colors.
func _produced_mana(object_id: int, ability_id: StringName, resolve: bool = true) -> ManaCost:
	var obj: GameObject = state.objects.get(object_id)
	if obj == null or not (obj.definition is CardDefinition):
		return null
	var ab: Ability = (obj.definition as CardDefinition).find_ability(ability_id)
	if ab == null:
		ab = _ability_on(obj, ability_id)
	if ab == null:
		var mas: Array = (obj.definition as CardDefinition).mana_abilities()
		ab = mas[0] if not mas.is_empty() else null
	if ab == null:
		return null
	for fx in ab.effects:
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA" and mana_effect_happens(obj, fx):
			var asked := StackEntry.new()
			asked.source_id = obj.object_id
			asked.controller_id = obj.controller_id
			var amounts := _mana_amounts(obj, fx as AbilityEffect, asked)
			var raw := ManaCost.parse(_fill_marks(str(amounts[0]).repeat(int(amounts[1])), obj))
			if resolve:
				return resolve_mana(obj.controller_id, raw)
			## ("three mana of any one color": those three are the same)
			if int(amounts[1]) > 1 and not raw.choices.is_empty():
				raw.set_meta("one_color", true)
			return raw
	return null


## The colors a person asked for, one for each mana they could choose (action.extra.color: ["R"]; the last one goes for the rest), [] for
## whatever is needed.
var color_wish: Array = []


## What a person can choose for each mana this mana ability makes that could be several colors ([["W", "U"], ...], "C" for colorless), [] when
## there's nothing to choose. "Two mana of any one color" is one choice.
func mana_color_choices(object_id: int, ability_id: StringName) -> Array:
	var raw := _produced_mana(object_id, ability_id, false)
	if raw == null:
		return []
	var out: Array = raw.choices.map(func(opt: Variant) -> Array: return hues_of(opt, int(state.awaiting.get("player_id", 0))))
	if raw.has_meta("one_color") and not out.is_empty():
		out = [out[0]]
	return out if out.any(func(h: Array) -> bool: return h.size() > 1) else []


## The mana one choice in a mana text can be ("CI": the colors of the player's commanders).
func hues_of(opt: Array, player_id: int) -> Array:
	var out: Array = []
	for c in opt:
		for one in (commander_identity(player_id) if str(c) == "CI" else [str(c)]):
			if str(one) in ["W", "U", "B", "R", "G", "C"] and not out.has(str(one)):
				out.append(str(one))
	return out


## Picks the colors for "one mana of any color" style mana as it is produced (CR 106.5). Prefers a color
## the payment in progress still needs. "{CI}" means a color in the player's commander's color identity;
## with no such color nothing is produced.
func resolve_mana(player_id: int, produced: ManaCost) -> ManaCost:
	if produced == null or produced.choices.is_empty():
		return produced
	var out := produced.duplicate_cost()
	out.choices = []
	var pool: ManaPool = mana.pool(player_id)
	var identity := commander_identity(player_id)
	var taken: Array = []
	for opt in produced.choices:
		var allowed: Array = []
		for c in opt:
			if str(c) == "CI":
				allowed.append_array(identity)
			else:
				allowed.append(str(c))
		if produced.differ:
			allowed = allowed.filter(func(ac: String) -> bool: return not taken.has(ac))
		if allowed.is_empty():
			continue
		var pick := str(allowed[0])
		if pool != null and _counts_colors():
			for nc in allowed:
				if str(nc).to_lower() in ["w", "u", "b", "r", "g"] and int(pool.get(str(nc).to_lower())) == 0 and not taken.has(str(nc)):
					pick = str(nc)
					break
		for c in allowed:
			var key := str(c).to_lower()
			## Only the five colors are counted; anything else ("c", an unresolved marker) has no pool field.
			if not key in ["w", "u", "b", "r", "g"]:
				continue
			var have: int = int(out.get(key))
			if pool != null:
				have += int(pool.get(key))
			if _payment != null and int(_payment.get(key)) > have:
				pick = str(c)
				break
		var wish := str(color_wish[mini(taken.size(), color_wish.size() - 1)]) if not color_wish.is_empty() else ""
		if wish != "" and allowed.has(wish):
			pick = wish
		taken.append(pick)
		var pk := pick.to_lower()
		if pk in ["w", "u", "b", "r", "g"]:
			out.set(pk, int(out.get(pk)) + 1)
		else:
			out.colorless += 1
	return out


## "Whenever you tap a land for mana while you're the monarch, add an additional one mana of any color."
## Read from the permanents' Oracle text (Regal Behemoth); each copy adds one.
func _monarch_land_bonus(player_id: int, tapped: GameObject) -> void:
	if state.monarch_id != player_id or not (tapped.definition is CardDefinition) or not (tapped.definition as CardDefinition).is_land():
		return
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != player_id or not (o.definition is CardDefinition) or o.phased_out:
			continue
		if (o.definition as CardDefinition).oracle_text.to_lower().contains("whenever you tap a land for mana while you're the monarch"):
			mana.add(player_id, resolve_mana(player_id, ManaCost.parse("{W|U|B|R|G}")))


## The colors a land an opponent controls could produce ("Exotic Orchard"): W U B R G letters, no repeats.
func opponent_land_colors(player_id: int) -> Array:
	return _land_colors(player_id, false)


## The colors a land you control could produce (Reflecting Pool).
func own_land_colors(player_id: int) -> Array:
	return _land_colors(player_id, true)


## A mana ability's text with every mark whose colors depend on what's around swapped for symbols.
func _fill_marks(mana_text: String, obj: GameObject) -> String:
	if mana_text.contains("{OPP}"):
		var opp := opponent_land_colors(obj.controller_id)
		mana_text = mana_text.replace("{OPP}", "{%s}" % "|".join(PackedStringArray(opp)) if not opp.is_empty() else "")
	if mana_text.contains("{OWN}"):
		var own_cols := own_land_colors(obj.controller_id)
		mana_text = mana_text.replace("{OWN}", "{%s}" % "|".join(PackedStringArray(own_cols)) if not own_cols.is_empty() else "")
	mana_text = own_marks(mana_text, obj.controller_id, obj)
	if mana_text.contains("|CHOSEN}"):
		mana_text = mana_text.replace("|CHOSEN}", ("|%s}" % obj.chosen_color) if obj.chosen_color != "" else "}")
	if mana_text.contains("{CHOSEN}"):
		mana_text = mana_text.replace("{CHOSEN}", "{%s}" % obj.chosen_color if obj.chosen_color != "" else "")
	return mana_text


## Mana whose colors depend on what's around, in OracleIr._mana_text's marks: {OWN_OF gates} a color a Gate you control could produce, {OWN_TYPE
## gates} colorless too, {OWN_AMONG legendary permanents} a color among them, {OWN_EACH permanents} one of each color among them, {OWN_EXILED} a
## color of the cards exiled with `src`, {OWN_SELF} one of `src`'s own colors (CR 106.7).
func own_marks(text: String, pid: int, src: GameObject) -> String:
	return _own_marks(text, pid, src) if text.contains("{OWN_") else text


## "As you create your deck, circle two of the colors below." (Cryptic Spires): nobody can draw a circle here, so it's the two colors of
## their commander that player's cards ask for most.
func circled(pid: int) -> Array:
	if not state.circled.has(pid):
		var of := commander_identity(pid)
		if of.is_empty():
			of = ["W", "U", "B", "R", "G"]
		var asked := {}
		for o in state.objects.values():
			if (o as GameObject).owner_id == pid and (o as GameObject).definition is CardDefinition:
				for h in of:
					asked[h] = int(asked.get(h, 0)) + ((o as GameObject).definition as CardDefinition).mana_cost.count(str(h))
		var order := of.duplicate()
		order.sort_custom(func(a: Variant, b: Variant) -> bool: return int(asked.get(a, 0)) > int(asked.get(b, 0)) or (int(asked.get(a, 0)) == int(asked.get(b, 0)) and of.find(a) < of.find(b)))
		state.circled[pid] = order.slice(0, 2)
	return state.circled[pid]


func _own_marks(text: String, pid: int, src: GameObject) -> String:
	var rx := RegEx.create_from_string("\\{OWN_([A-Z]+)(?: ([^}]+))?\\}")
	var out := text
	var m := rx.search(out)
	while m != null:
		## "Double the amount of each type of unspent mana you have."
		if m.get_string(1) == "POOL":
			var unspent: ManaPool = mana.pool(pid)
			var again := ""
			for pair in [["W", "w"], ["U", "u"], ["B", "b"], ["R", "r"], ["G", "g"], ["C", "colorless"]]:
				if unspent != null:
					var more := int(unspent.get(pair[1]))
					for e in unspent.restricted:
						more += int((e as Dictionary)["n"]) if str((e as Dictionary)["c"]) == str(pair[1]) else 0
					again += ("{%s}" % pair[0]).repeat(more)
			out = out.substr(0, m.get_start()) + again + out.substr(m.get_end())
			m = rx.search(out)
			continue
		var q: Dictionary = OracleIr.own_group(m.get_string(2)) if m.get_string(2) != "" and m.get_string(1) != "YARD" else {}
		var hues := {}
		match m.get_string(1):
			"CIRCLED":
				for c in circled(src.owner_id if src != null else pid):
					hues[str(c)] = true
			"OF", "TYPE":
				for c in _land_colors(pid, true, q, m.get_string(1) == "TYPE"):
					hues[c] = true
			"AMONG", "EACH":
				for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var o: GameObject = state.objects.get(oid)
					if o != null and o.controller_id == pid and Query._matches(o, src, q):
						for c in o.colors_now():
							hues[str(c)] = true
			## "among legendary creature cards in your graveyard", "a color of a card in your graveyard"
			"YARD":
				var kind: Dictionary = OracleIr.own_group(m.get_string(2), true)
				for gid in state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids:
					var dead: GameObject = state.objects.get(gid)
					if dead != null and Query._matches(dead, src if src != null else dead, kind):
						for c in dead.colors_now():
							hues[str(c)] = true
			"NOTED":
				out = out.substr(0, m.get_start()) + (str(src.marks.get("noted_mana", "")) if src != null else "") + out.substr(m.get_end())
				m = rx.search(out)
				continue
			"SELF":
				for c in (src.colors_now() if src != null else []):
					hues[str(c)] = true
			"EXILED":
				for x in state.objects.values():
					var gone := x as GameObject
					if gone != null and gone.zone == EngineEnums.ZoneId.EXILE and src != null and (int(gone.marks.get("exiled_with", 0)) == src.object_id or src.imprinted.has(gone.object_id)):
						for c in gone.colors_now():
							hues[str(c)] = true
		var list := ["W", "U", "B", "R", "G", "C"].filter(func(c: String) -> bool: return hues.has(c))
		var said := ""
		if not list.is_empty():
			said = "{%s}" % ("}{" if m.get_string(1) == "EACH" or m.get_string(2) == "EACH" else "|").join(PackedStringArray(list))
		out = out.substr(0, m.get_start()) + said + out.substr(m.get_end())
		m = rx.search(out)
	return out


## The types of mana a permanent could produce (CR 106.7): letters, C for colorless. Abilities that ask what other lands could produce
## don't count.
func could_make(o: GameObject) -> Array:
	var found := {}
	for a in layers.abilities_for(state, o):
		for fx in ((a as Ability).effects if (a as Ability).kind == &"MANA" else []):
			if not (fx is AbilityEffect) or (fx as AbilityEffect).kind != &"ADD_MANA":
				continue
			var t := str((fx as AbilityEffect).params.get("mana", ""))
			if t.contains("OPP") or t.contains("OWN"):
				continue
			if o.chosen_color != "":
				t = t.replace("{CHOSEN}", "{%s}" % o.chosen_color).replace("|CHOSEN}", "|%s}" % o.chosen_color)
			else:
				t = t.replace("{CHOSEN}", "").replace("|CHOSEN}", "}")
			var raw := ManaCost.parse(t)
			for pair in [["W", raw.w], ["U", raw.u], ["B", raw.b], ["R", raw.r], ["G", raw.g], ["C", raw.colorless]]:
				if int(pair[1]) > 0:
					found[pair[0]] = true
			for opt in raw.choices:
				for c in opt:
					if str(c) == "CI":
						for ci in commander_identity(o.controller_id):
							found[str(ci)] = true
					elif str(c) in ["W", "U", "B", "R", "G", "C"]:
						found[str(c)] = true
	return found.keys()


func _land_colors(player_id: int, own: bool, only: Dictionary = {}, types: bool = false) -> Array:
	var found := {}
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o == null or (o.controller_id == player_id) != own or not (o.definition is CardDefinition):
				continue
			if not layers.is_land(state, o) or not (only.is_empty() or Query._matches(o, o, only)):
				continue
			for c in could_make(o):
				if types or c != "C":
					found[c] = true
	var out: Array = []
	for c in ["W", "U", "B", "R", "G", "C"]:
		if found.has(c):
			out.append(c)
	return out


## False for a mana ability that would make no mana right now (Exotic Orchard with no opposing lands).
func _mana_text_makes_mana(obj: GameObject, ab: Ability) -> bool:
	for fx in ab.effects:
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA" and str((fx as AbilityEffect).params.get("mana", "")).contains("OPP"):
			return not opponent_land_colors(obj.controller_id).is_empty()
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA" and str((fx as AbilityEffect).params.get("mana", "")).contains("{OWN_"):
			return own_marks(str((fx as AbilityEffect).params["mana"]), obj.controller_id, obj) != ""
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA" and str((fx as AbilityEffect).params.get("mana", "")).contains("OWN"):
			return not own_land_colors(obj.controller_id).is_empty()
	return true


## Colors (W, U, B, R, G) in the color identity of the player's commander(s).
func commander_identity(player_id: int) -> Array:
	var found := {}
	if player_id >= 0 and player_id < state.players.size():
		for cid in state.players[player_id].commander_ids:
			var obj: GameObject = state.objects.get(cid)
			if obj != null and obj.definition is CardDefinition:
				for c in (obj.definition as CardDefinition).color_identity:
					found[str(c)] = true
	var out: Array = []
	for c in ["W", "U", "B", "R", "G"]:
		if found.has(c):
			out.append(c)
	return out


## One entry per mana the player could make right now: the pool plus every untapped source. Each entry
## lists the colors that mana can be ("C" is colorless).
func mana_slots(player_id: int) -> Array:
	var slots: Array = []
	_slot_ties = []
	## ("!" in a slot: mana that can't pay for generic costs, Jegantha)
	var pool: ManaPool = mana.pool(player_id)
	if pool != null:
		pool.only = _only_mana_from()
		## (restricted mana counts only for what it may pay for: ManaPool.usable)
		## ("S" in a slot: that mana comes from a snow source)
		for key in ["w", "u", "b", "r", "g", "colorless"]:
			var there := pool.usable(key)
			var tied := pool.colored_only(key)
			for ki in there:
				var one := [key.to_upper() if key != "colorless" else "C"]
				if ki >= there - tied:
					one.append("!")
				slots.append(one + ["S"] if ki < int(pool.snowy.get(key, 0)) else one)
	var by_object := {}
	for a in _legal_mana_abilities(player_id):
		var ga := a as GameAction
		## (mana that costs a card or creature is the player's own decision: it counts once it's in the pool)
		if _consumes_cards(ga.object_id, ga.ability_id):
			continue
		var raw := _produced_mana(ga.object_id, ga.ability_id, false)
		if raw != null:
			var made_by := _ability_on(state.objects.get(ga.object_id), ga.ability_id)
			if made_by != null and bool(_spend_only_of(made_by).get("no_generic", false)):
				raw.set_meta("colored_only", true)
			if not by_object.has(ga.object_id):
				by_object[ga.object_id] = []
			(by_object[ga.object_id] as Array).append([raw, _taps_only(ga)])
	var identity := commander_identity(player_id)
	var tap_rules := TapMana.all_rules(self)
	for oid in by_object.keys():
		var best := _best_way(by_object[oid], identity)
		var list: Array = [by_object[oid][best][0]] if best >= 0 else (by_object[oid] as Array).map(func(w: Array) -> ManaCost: return w[0])
		by_object[oid] = list
		var from_snow := is_snow(state.objects.get(int(oid)))
		if not tap_rules.is_empty():
			slots.append_array(TapMana.slots(self, tap_rules, player_id, state.objects.get(int(oid)), list, identity, from_snow))
			continue
		if list.size() > 1:
			## One land with several abilities (a dual-type land) taps for just one of them.
			var union: Array = []
			for raw in list:
				for slot in _slots_of(raw, identity):
					for c in slot:
						if not union.has(c):
							union.append(c)
			slots.append(union + ["S"] if from_snow else union)
		else:
			var from := slots.size()
			var tied_too := (list[0] as ManaCost).has_meta("colored_only")
			slots.append_array(_slots_of(list[0], identity).map(func(sl: Array) -> Array: return sl + (["S"] if from_snow else []) + (["!"] if tied_too else [])))
			if (list[0] as ManaCost).has_meta("one_color"):
				_slot_ties.append(range(from, slots.size()))
			elif (list[0] as ManaCost).differ:
				_slot_ties.append({"differ": range(from, slots.size())})
	## Filter lands and Signets ("{1}, {T}: Add {B}{R}") turn one mana into two: with something to pay their {1} from,
	## each is one more mana that can be either colour.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for foid in bf.object_ids:
			var fo: GameObject = state.objects.get(foid)
			if fo == null or fo.controller_id != player_id or fo.tapped or not (fo.definition is CardDefinition) or by_object.has(fo.object_id):
				continue
			for fa in _active_abilities(fo):
				var fab := fa as Ability
				if fab == null or not fab.is_mana() or activation_locked(fo, true, fab):
					continue
				var fcost := _pool_cost_of(fab, fo)
				if fcost == null or not _mana_text_makes_mana(fo, fab):
					continue
				var fraw := _produced_mana(fo.object_id, fab.ability_id, false)
				if fraw == null:
					continue
				var fgain := _slots_of(fraw, identity)
				var fnet := fgain.size() - fcost.cmc()
				if fnet <= 0 or slots.size() < fcost.cmc():
					continue
				var funion: Array = []
				for fs in fgain:
					for fc in fs:
						if not funion.has(fc):
							funion.append(fc)
				for _k in fnet:
					slots.append(funion.duplicate())
				break
	## "Whenever enchanted land is tapped for mana, its controller adds an additional {G}." (Wild Growth): more from that land.
	for loid in by_object.keys():
		var lo: GameObject = state.objects.get(int(loid))
		if lo == null or not layers.is_land(state, lo):
			continue
		for extra_text in aura_extra_mana(lo):
			slots.append_array(_slots_of(ManaCost.parse(str(extra_text)), identity))
	return slots


## The slots of the last mana_slots() that must all be one color ("Add three mana of any one color"): lists of indexes.
var _slot_ties: Array = []


## The extra mana Auras on this land add when it's tapped for mana (a triggered mana ability, CR 605.1b: it doesn't use the
## stack). "one mana of the chosen color" is the Aura's chosen color (Utopia Sprawl).
func aura_extra_mana(land: GameObject) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null or land == null:
		return out
	for aid in bf.sources():
		var au: GameObject = state.objects.get(aid)
		if au == null or au.attached_to != land.object_id or not (au.definition is CardDefinition):
			continue
		for a in (au.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or ab.unparsed or not ab.speaks(au, "extra_mana"):
				continue
			var t := str(ab.static_spec["extra_mana"])
			if t.contains("CHOSEN"):
				if au.chosen_color == "":
					continue
				t = t.replace("{CHOSEN}", "{%s}" % au.chosen_color)
			## ("... adds an additional {G} for each Elf")
			if ab.static_spec.has("extra_times"):
				t = t.repeat(maxi(0, amount_now(au, ab.static_spec["extra_times"])))
				if t == "":
					continue
			out.append(t)
	return out


func _slots_of(raw: ManaCost, identity: Array) -> Array:
	var out: Array = []
	for pair in [["W", raw.w], ["U", raw.u], ["B", raw.b], ["R", raw.r], ["G", raw.g], ["C", raw.colorless + raw.generic]]:
		for _i in int(pair[1]):
			out.append([pair[0]])
	for opt in raw.choices:
		var allowed: Array = []
		for c in opt:
			if str(c) == "CI":
				allowed.append_array(identity)
			else:
				allowed.append(str(c))
		if not allowed.is_empty():
			out.append(allowed)
	return out


## "R/G  W  C" - one group per mana the player can make now, listing the colors it can be. For tooltips.
func mana_summary(player_id: int) -> String:
	var parts: PackedStringArray = PackedStringArray()
	for slot in mana_slots(player_id):
		parts.append("/".join(PackedStringArray((slot as Array).filter(func(c: Variant) -> bool: return str(c) != "S"))))
	return "  ".join(parts) if not parts.is_empty() else "none"


## Every way to pay the hybrid and Phyrexian symbols of `cost` as {cost: plain ManaCost, life: int}.
## Colored options come before generic "2" before life, so the first affordable variant avoids life loss.
func hybrid_variants(cost: ManaCost) -> Array:
	var base := cost.duplicate_cost()
	base.hybrid = []
	var variants: Array = [{"cost": base, "life": 0}]
	for sym in cost.hybrid:
		var options: Array = []
		for o in (sym as Array):
			if not str(o).is_valid_int() and str(o) != "P":
				options.append(str(o))
		## ("{2/W}"; "{B} or {3}" is kept as "{3/B}")
		for o2 in (sym as Array):
			if str(o2).is_valid_int():
				options.append(str(o2))
		if (sym as Array).has("P"):
			options.append("P")
		var next: Array = []
		var seen := {}
		for v in variants:
			for o in options:
				var c: ManaCost = (v.cost as ManaCost).duplicate_cost()
				var life := int(v.life)
				match o:
					"W": c.w += 1
					"U": c.u += 1
					"B": c.b += 1
					"R": c.r += 1
					"G": c.g += 1
					"C": c.colorless += 1
					"S": c.snow += 1
					"P": life += 2
					_: c.generic += int(o)
				## ("No more than one mana of each color may be spent this way.")
				if cost.apart and (c.w - base.w > 1 or c.u - base.u > 1 or c.b - base.b > 1 or c.r - base.r > 1 or c.g - base.g > 1):
					continue
				## (the same colors in another order are the same payment: {B/R}{B/R}{B/R} has four, not eight)
				var tells := [c.w, c.u, c.b, c.r, c.g, c.colorless, c.snow, c.generic, life]
				if not seen.has(tells):
					seen[tells] = true
					next.append({"cost": c, "life": life})
		variants = next
	return variants


## The cheapest affordable way to pay `cost`'s hybrid symbols; the first variant when none is affordable.
func resolve_hybrid(player_id: int, cost: ManaCost) -> Dictionary:
	var variants := hybrid_variants(cost)
	for v in variants:
		if _variant_ok(player_id, v):
			return v
	## (an X that "one mana of each color" can't pay for: a price nobody can pay)
	if variants.is_empty():
		var never := cost.duplicate_cost()
		never.hybrid = []
		never.generic += 10000
		return {"cost": never, "life": 0}
	return variants[0]


func _variant_ok(player_id: int, v: Dictionary) -> bool:
	if int(v.life) > 0 and (not state.players[player_id].can_pay(int(v.life)) or cant_pay_with("life")):
		return false
	return _can_afford_plain(player_id, v.cost)


## True if the player's pool and untapped mana sources can pay `cost`, colors included.
func can_afford(player_id: int, cost: ManaCost) -> bool:
	cost = LooseMana.fit(self, player_id, cost)
	if cost.hybrid.is_empty():
		return _can_afford_plain(player_id, cost)
	for v in hybrid_variants(cost):
		if _variant_ok(player_id, v):
			return true
	return false


func _can_afford_plain(player_id: int, cost: ManaCost) -> bool:
	var slots := mana_slots(player_id)
	var pips: Array = []
	for pair in [["W", cost.w], ["U", cost.u], ["B", cost.b], ["R", cost.r], ["G", cost.g], ["C", cost.colorless], ["S", cost.snow]]:
		for _i in int(pair[1]):
			pips.append(pair[0])
	if pips.size() + cost.generic > slots.size():
		return false
	return _afford_with_ties(pips, slots, _slot_ties.slice(0, 3), cost.generic)


## Tries each color for mana that comes in one color.
func _afford_with_ties(pips: Array, slots: Array, ties: Array, generic: int) -> bool:
	var used: Array = []
	used.resize(slots.size())
	used.fill(false)
	if not _assign_pips(pips, 0, slots, used, generic):
		return false
	if ties.is_empty() or pips.is_empty():
		return true
	## ("two mana of different colors": each choice for the first leaves the others without it)
	if ties[0] is Dictionary:
		var group: Array = ties[0]["differ"]
		if group.size() < 2:
			return _afford_with_ties(pips, slots, ties.slice(1), generic)
		for c in slots[int(group[0])]:
			if str(c) == "S":
				continue
			var apart := slots.duplicate()
			apart[int(group[0])] = [c, "S"] if (slots[int(group[0])] as Array).has("S") else [c]
			for i in group.slice(1):
				apart[int(i)] = (slots[int(i)] as Array).filter(func(o: Variant) -> bool: return str(o) != str(c))
			if _afford_with_ties(pips, apart, [{"differ": group.slice(1)}] + ties.slice(1), generic):
				return true
		return false
	var tie: Array = ties[0]
	for c in slots[int(tie[0])]:
		if str(c) == "S":
			continue
		var fixed := slots.duplicate()
		for i in tie:
			fixed[int(i)] = [c, "S"] if (slots[int(i)] as Array).has("S") else [c]
		if _afford_with_ties(pips, fixed, ties.slice(1), generic):
			return true
	return false


func _assign_pips(pips: Array, i: int, slots: Array, used: Array, generic: int) -> bool:
	if i >= pips.size():
		var free := 0
		for u in used.size():
			if not used[u] and not (slots[u] as Array).has("!"):
				free += 1
		return free >= generic
	var seen := {}
	for j in slots.size():
		if used[j] or not (slots[j] as Array).has(pips[i]):
			continue
		var key := ",".join(PackedStringArray(slots[j]))
		if seen.has(key):
			continue
		seen[key] = true
		used[j] = true
		var ok := _assign_pips(pips, i + 1, slots, used, generic)
		used[j] = false
		if ok:
			return true
	return false


## Pays `cost` right now from the pool and untapped sources (special actions, ward, echo ...). False, with nothing
## spent, when it can't be paid.
func pay_now(player_id: int, cost: ManaCost) -> bool:
	var c := LooseMana.fit(self, player_id, cost).duplicate_cost()
	if not c.hybrid.is_empty():
		var pick := resolve_hybrid(player_id, c)
		if int(pick.life) > 0 and not state.players[player_id].can_pay(int(pick.life)):
			return false
		c = pick.cost
		if not _can_afford_plain(player_id, c):
			return false
		pay_life(player_id, int(pick.life))
	if not _can_afford_plain(player_id, c):
		return false
	var saved := _payment
	_payment = c
	## Paying in the middle of resolving something ("you may pay {G}. If you do ...") isn't a moment a player has priority, but
	## tapping lands for it is still allowed.
	var was_paying_now := _paying_now
	_paying_now = true
	var ok := _auto_finish_payment(player_id)
	_paying_now = was_paying_now
	_payment = saved
	return ok


## A triggered-ability-like stack entry made by the engine itself (ward, madness, miracle, cycling's draw ...).
func put_synthetic(source: GameObject, controller: int, effects: Array, ctx: Dictionary, source_id: int = 0) -> StackEntry:
	var entry := StackEntry.new()
	entry.stack_id = state.next_stack_id
	state.next_stack_id += 1
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.object_id = 0
	entry.source_id = source.object_id if source != null else source_id
	entry.controller_id = controller
	entry.ability_id = &"keyword"
	entry.effects = effects.duplicate()
	entry.ctx = ctx.duplicate()
	(state.stack as MagicStack).push(entry)
	state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, controller, {
		object_id = entry.source_id,
		stack_id = entry.stack_id,
		trigger = true,
	})
	return entry


## A card in exile its controller may play: "you may play it this turn" (impulse draw), or a permission on a permanent
## that exiled it ("you may play lands and cast spells from among cards exiled with ~", Theater of Horrors).
func can_play_from_exile(pid: int, obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.EXILE:
		return false
	if obj.may_play_controller == pid or not PlayEffects.allowed(self, pid, obj).is_empty():
		return true
	## The copy of a prepared creature's spell: only that creature's controller (CR 722.3c).
	if obj.spell_copy and obj.marks.has("prepared_by"):
		var prep: GameObject = state.objects.get(int(obj.marks["prepared_by"]))
		return prep != null and prep.zone == EngineEnums.ZoneId.BATTLEFIELD and not prep.phased_out and prep.controller_id == pid and int(prep.marks.get("prepared_copy", 0)) == obj.object_id
	return false


## "You may play lands / cast creature spells from the top of your library." (Courser of Kruphix, Elven Chorus, Future Sight):
## the permissions on permanents this player controls, as [{lands, spells}] (empty when there are none).
func play_from_top_permissions(pid: int, key: String = "play_from_top") -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != pid or o.face_down or not (o.definition is CardDefinition):
			continue
		if layers != null and layers.loses_abilities(state, o):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and not ab.unparsed and ab.static_spec.has(key) \
					and (layers == null or layers.condition_met(state, o, ab.static_spec.get("condition", {}))):
				out.append({"source": o, "spec": ab.static_spec[key]})
	return out


## "You may play lands from your graveyard." (Crucible of Worlds): a card in this player's own graveyard that such a permission covers.
## (one with a limit or something more to it is ZoneCasts': its lands count here, its spells are cast with mode "own_cast")
func can_play_from_graveyard(pid: int, obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.GRAVEYARD or not (obj.definition is CardDefinition):
		return false
	return (yard_is(pid, obj) and _plain_from(pid, obj)) or KeywordRules.OwnCasts.ZoneCasts.land_key(self, pid, obj) != ""


## Whether that card in a graveyard counts as one in this player's, for playing it ("as though those cards were in your graveyard").
func yard_is(pid: int, obj: GameObject) -> bool:
	return obj.owner_id == pid or (not state.yards_mine.is_empty() and int(state.yards_mine.get(pid, -1)) == state.turn_number)


## "Other players can't play lands or cast spells from their graveyards this turn."
func yard_shut(pid: int) -> bool:
	return state.yards_mine.keys().any(func(p: Variant) -> bool: return int(p) != pid and int(state.yards_mine[p]) == state.turn_number)


func _plain_from(pid: int, obj: GameObject) -> bool:
	if obj.zone == EngineEnums.ZoneId.GRAVEYARD and not PlayEffects.allowed(self, pid, obj).is_empty():
		return true
	var is_land_card := (obj.definition as CardDefinition).is_land()
	for perm in play_from_top_permissions(pid, "play_from_graveyard" if obj.zone == EngineEnums.ZoneId.GRAVEYARD else "play_from_top"):
		var spec: Dictionary = (perm as Dictionary)["spec"]
		if is_land_card:
			if bool(spec.get("lands", false)):
				return true
			continue
		for f in spec.get("spells", []):
			if (f as Dictionary).is_empty() or Query._matches(obj, (perm as Dictionary)["source"], f as Dictionary):
				return true
	return false


## The top card of this player's library may be played now through such a permission (only the top card, and only its owner).
func can_play_from_top(pid: int, obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.LIBRARY or obj.owner_id != pid or not (obj.definition is CardDefinition):
		return false
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	if lib == null or lib.object_ids.is_empty() or int(lib.object_ids[0]) != obj.object_id:
		return false
	return _plain_from(pid, obj) or KeywordRules.OwnCasts.ZoneCasts.land_key(self, pid, obj) != "" or not PlayEffects.allowed(self, pid, obj).is_empty()


## "You get {E}{E}" (CR 107.14), with "you get that many plus one / twice that many instead" (static `energy_gain`: {add} or {mult}).
func get_energy(player_id: int, n: int) -> void:
	if n <= 0 or player_id < 0 or player_id >= state.players.size():
		return
	var add := 0
	var mult := 1
	for oid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != player_id or not (o.definition is CardDefinition) or (layers != null and layers.loses_abilities(state, o)):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "energy_gain"):
				var more: Dictionary = ab.static_spec["energy_gain"]
				add += int(more.get("add", 0))
				mult *= int(more.get("mult", 1))
	## (CR 616.1: the player picks the order, adding first is never worse)
	n = give_player_counters(player_id, "energy", (n + add) * mult, player_id)
	Events.tell(self, "EV_ENERGY", {"player": player_id, "n": n})


## Something a condition may ask about this turn (PlayerState.turn_facts).
func note_fact(player_id: int, what: String, n: int = 1) -> void:
	if player_id >= 0 and player_id < state.players.size():
		state.players[player_id].turn_facts[what] = int(state.players[player_id].turn_facts.get(what, 0)) + n


## Discarding (CR 701.8): a card with madness goes to exile and its owner may cast it (CR 702.35).
func discard_card(player_id: int, object_id: int) -> GameObject:
	var obj: GameObject = state.objects.get(object_id)
	if obj == null:
		return null
	## "Spells and abilities your opponents control can't cause you to discard cards."
	if state.forced_by >= 0 and state.forced_by != player_id and RuleWords.standing(state, "no_forced_discard").any(func(p: Array) -> bool:
			return (p[0] as GameObject).controller_id == player_id):
		return null
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	obj.discarded_turn = state.turn_number
	note_fact(player_id, "discarded")
	## "If a spell or ability an opponent controls causes you to discard ~, put it onto the battlefield instead of putting it into your
	## graveyard." (CR 614.1a: it's still discarded)
	if def != null and state.forced_by >= 0 and state.forced_by != player_id:
		for ab in def.abilities:
			if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).static_spec.has("discard_lands"):
				var how: Dictionary = (ab as Ability).static_spec["discard_lands"]
				if int(how["n"]) > 0:
					(obj.marks.get_or_add("enter_with", []) as Array).append({"name": str(how["name"]), "n": int(how["n"])})
				var here: GameObject = state.zones.move(object_id, EngineEnums.ZoneId.BATTLEFIELD, obj.owner_id)
				if here != null and triggers != null:
					triggers.on_discarded(self, here, obj.owner_id)
				return here
	if def != null and not def.is_land() and kw.kw_of(obj).has("madness"):
		var ex: GameObject = state.zones.move(object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
		if ex != null:
			var fx := AbilityEffect.new()
			fx.kind = &"MADNESS"
			fx.params = {"object_id": ex.object_id}
			put_synthetic(null, obj.owner_id, [fx], {}, ex.object_id)
			if triggers != null:
				triggers.on_discarded(self, ex, obj.owner_id)
		return ex
	var gone: GameObject = state.zones.move(object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	if gone != null:
		gone.discarded_turn = state.turn_number
		if _discards_on_top(player_id) and gone.zone == EngineEnums.ZoneId.GRAVEYARD:
			var told: Array = state.log.events.filter(func(e: GameEvent) -> bool: return e.type == EngineEnums.EventType.ZONE_CHANGE and int(e.payload.get("to_id", 0)) == gone.object_id)
			state.diverted.append({"id": gone.object_id, "pid": player_id, "ev": told.back() if not told.is_empty() else null})
		if triggers != null:
			triggers.on_discarded(self, gone, obj.owner_id)
	return gone


## "If an effect causes you to discard a card, discard it, but you may put it on top of your library instead of into your graveyard." (static
## `discard_on_top` EFFECT, Library of Leng; FOE: only what an opponent's spell or ability makes you discard, Nephalia Academy). Not for costs, and
## "you may discard a card. If you do" is one (CR 118.12). A bot never takes it.
func _discards_on_top(pid: int) -> bool:
	if state.resolving <= 0 or _act_paying or not interactive_seats.has(pid) or executor == null or executor.doing_now("PAY_OPTIONAL"):
		return false
	return RuleWords.standing(state, "discard_on_top").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid \
		and (str((p[1] as Dictionary)["discard_on_top"]) == "EFFECT" or (state.forced_by >= 0 and state.forced_by != pid)))


## Whether a card that may still go on top of the library is waiting for its answer; it's asked here once nothing is resolving (while something
## is, AbilityExecutor asks before the next thing it does).
func _choosing_where() -> bool:
	if state.diverted.is_empty() or executor == null:
		return false
	if state.resolving > 0 or asking() or state.mode in [EngineEnums.EngineMode.CASTING, EngineEnums.EngineMode.ACTIVATING, EngineEnums.EngineMode.PAYING_COSTS]:
		return true
	var fx := AbilityEffect.new()
	fx.kind = &"DIVERT"
	var entry := StackEntry.new()
	entry.stack_id = state.next_stack_id
	state.next_stack_id += 1
	entry.kind = StackEntry.Kind.TRIGGERED
	entry.controller_id = int((state.diverted[0] as Dictionary)["pid"])
	entry.effects = [fx]
	entry.ctx = {"as_enters": true}
	var stack := state.stack as MagicStack
	stack.push(entry)
	if executor.resolve(self, entry):
		stack.remove_by_stack_id(entry.stack_id)
		return false
	return true


## "Becomes an artifact creature until end of turn" (crew and friends).
func animate_until_eot(obj: GameObject, types: Array) -> void:
	var effect := ContinuousEffect.new()
	effect.object_ids = [obj.object_id]
	effect.source_id = obj.object_id
	effect.controller_id = obj.controller_id
	effect.timestamp = state.next_timestamp
	state.next_timestamp += 1
	effect.until_eot = true
	for t in types:
		effect.add_types.append(str(t))
	state.effects.append(effect)


## Removes a spell or ability from the stack without resolving it (ward, counterspells).
func counter_entry(stack_id: int) -> bool:
	for pending in (state.stack as MagicStack).entries:
		var pe := pending as StackEntry
		if pe.stack_id == stack_id and entry_cant_be_countered(pe):
			return false
	var found: StackEntry = (state.stack as MagicStack).remove_by_stack_id(stack_id)
	if found == null:
		return false
	if found.object_id != 0:
		var obj: GameObject = state.objects.get(found.object_id)
		note_countered(found)
		if obj != null and obj.zone == EngineEnums.ZoneId.STACK:
			state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	return true


## "If a creature spell you cast this turn was countered by a spell or ability an opponent controlled, ..." (Summoning Trap)
func note_countered(e: StackEntry) -> void:
	var o: GameObject = state.objects.get(e.object_id) if e != null and e.kind == StackEntry.Kind.SPELL else null
	var by := Events.acting(self)
	if o == null or not (o.definition is CardDefinition) or by < 0 or by == e.controller_id:
		return
	for t in ["creature", "artifact", "enchantment", "planeswalker", "instant", "sorcery"]:
		if (o.definition as CardDefinition).type_line.to_lower().contains(t):
			note_fact(e.controller_id, "countered_" + t)


## The largest X an ability with `per` {X} symbols and the fixed cost `base` can be activated with right now.
func max_x_for(player_id: int, base: ManaCost, per: int = 1) -> int:
	var n := 0
	for i in range(0, 40):
		var c := base.duplicate_cost()
		c.name_x(i * per)
		## (hybrid symbols, and an X only certain colors may pay for, are part of what has to be paid)
		if not (_can_afford_plain(player_id, c) if c.hybrid.is_empty() else can_afford(player_id, c)):
			break
		n = i
	return n


## Largest X for an activated ability on the battlefield (the table lists X = 1, 2, 3 ... as menu entries).
func max_x_of_ability(player_id: int, obj: GameObject, ab: Ability) -> int:
	var open := x_choices_of_ability(player_id, obj, ab)
	return int(open[0]) if not open.is_empty() else 0


## The numbers a player can name as X (or as "any number") for an activated ability, largest first; [] when it names none.
func x_choices_of_ability(player_id: int, obj: GameObject, ab: Ability) -> Array:
	var counted := CostManager.AbilityCosts.counts(ab)
	var most := _max_x_by_mana(player_id, obj, ab)
	if counted:
		return CostManager.AbilityCosts.numbers(self, obj, ab, most)
	if most < 0:
		return []
	var low := 0
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).has("min_x"):
			low = int(r["min_x"])
	var fixed := x_set_by(obj, ab)
	if fixed >= 0:
		return [fixed] if fixed <= most else []
	return range(most, low - 1, -1)


## "{X}, {T}: Create a token that's a copy of the exiled card. X is the mana value of that card.": the X the ability itself sets; -1 for one you name.
func x_set_by(obj: GameObject, ab: Ability) -> int:
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).has("x_is"):
			var was_naming := _naming_x
			_naming_x = true
			var named := maxi(0, amount_now(obj, r["x_is"]))
			_naming_x = was_naming
			return named
	return -1


## (-1 when its cost has no {X})
func _max_x_by_mana(player_id: int, obj: GameObject, ab: Ability) -> int:
	var base := ability_mana(obj, ab, [], player_id)
	if base.x <= 0:
		return -1
	var per := base.x
	base.x = 0
	var saved := _afford_ctx
	var saved_ab := _afford_is_ability
	_afford_ctx = obj
	_afford_is_ability = true
	_afford_ab = ab
	var n := max_x_for(player_id, base, per)
	_afford_ab = null
	_afford_ctx = saved
	_afford_is_ability = saved_ab
	## ("tap X target lands": no more than there are)
	var cap := TargetingManager.TargetGroups.x_cap(self, ab.targets, obj.object_id)
	return n if cap < 0 else mini(n, cap)


## What the gold border asks: can this card be paid for right now (mana, plus convoke and delve)?
func can_afford_spell(player_id: int, obj: GameObject, cost: ManaCost) -> bool:
	return kw.afford(player_id, obj, cost)


func legal_attacker_ids(player_id: int) -> Array:
	return _legal_attacker_ids(player_id)


func _legal_attacker_ids(player_id: int) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var obj: GameObject = state.objects.get(oid)
		if obj == null or obj.controller_id != player_id:
			continue
		if obj.tapped:
			continue
		if not (obj.definition is CardDefinition) or not _is_creature_now(obj):
			continue
		if obj.summoned_this_turn and not _has_haste(obj) and not has_keyword(obj, "Can attack as though it had haste") and not AbilityExecutor.DipperEffects.MerlinEffects.quick(self, obj):
			continue
		## "~ can attack this turn as though it didn't have defender." (Skyclave Squid): a mark for this turn (CR 702.3b).
		if has_keyword(obj, "Defender") and int(obj.marks.get("ignore_defender_turn", -1)) != state.turn_number and not _defender_ignored(obj):
			continue
		## "~ can't attack.", "Target creature can't attack this turn." (Martyred Rusalka), "Enchanted creature can't attack you"
		if not CombatRules.may_attack_someone(self, obj):
			continue
		## ("Only land creatures can attack during that combat phase.")
		if not TurnManager.TurnRules.may_attack(state, obj):
			continue
		if layers != null and layers.combat_restricted(state, obj, true):
			continue
		if not _attack_allowed_vs_defenders(obj):
			continue
		out.append(obj.object_id)
	return out


## "Creatures you control can attack as though they didn't have defender." (Felothar, Arcades: CR 702.3b) on a permanent its controller
## controls.
func _defender_ignored(obj: GameObject) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	if CombatRules.has(self, obj, "ignores_defender"):
		return true
	## "As long as ~ has a counter on it, it can attack as though it didn't have defender." (Demon Wall, Pillar of War): its own
	## static, while the condition holds.
	if obj.definition is CardDefinition and not (layers != null and layers.loses_abilities(state, obj)):
		for sab in (obj.definition as CardDefinition).abilities:
			if sab is Ability and (sab as Ability).kind == &"STATIC" and bool((sab as Ability).static_spec.get("attack_despite_defender_self", false)) \
					and layers != null and layers.condition_met(state, obj, (sab as Ability).static_spec.get("condition", {}) as Dictionary):
				return true
	for sid in bf.sources():
		var src: GameObject = state.objects.get(sid)
		if src == null or src.controller_id != obj.controller_id or not (src.definition is CardDefinition):
			continue
		if not (src.definition as CardDefinition).oracle_text.contains("as though they didn't have defender") or (layers != null and layers.loses_abilities(state, src)):
			continue
		for ab in (src.definition as CardDefinition).abilities:
			if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).speaks(src, "attack_despite_defender") \
					and Query._matches(obj, src, (ab as Ability).static_spec["attack_despite_defender"] as Dictionary):
				return true
	return false


## CR 508.1c. ("~ can't attack unless defending player controls an Island." is read into a static by OracleIr.)
func _attack_allowed_vs_defenders(obj: GameObject) -> bool:
	if obj.face_down:
		return true
	var def := obj.definition as CardDefinition
	## "~ can't attack if defending player controls an untapped creature with power 3 or greater." (Goblin Mutant): some opponent
	## must have none.
	if def.oracle_text.contains("can't attack if defending player controls an untapped creature with power") and not (layers != null and layers.loses_abilities(state, obj)):
		var pm := RegEx.create_from_string("can't attack if defending player controls an untapped creature with power (\\d+) or greater").search(def.oracle_text)
		if pm != null:
			var any_open := false
			for dp in state.players:
				if dp.player_id == obj.controller_id or dp.lost:
					continue
				var big := false
				for boid in state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
					var bo: GameObject = state.objects.get(boid)
					if bo != null and bo.controller_id == dp.player_id and not bo.tapped and _is_creature_now(bo) and power_of(bo) >= int(pm.get_string(1)):
						big = true
						break
				if not big:
					any_open = true
			if not any_open:
				return false
	return true


## "Creatures you control can't have -1/-1 counters put on them" (Darksteel Angel): a static on any permanent forbids it.
func counters_prevented(obj: GameObject, counter: String) -> bool:
	var bfz: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bfz == null or obj == null:
		return false
	## "~ can't have counters put on it." (Tatterkite)
	if CombatRules.has(self, obj, "no_counters"):
		return true
	for boid in bfz.sources():
		var bsrc: GameObject = state.objects.get(boid)
		if bsrc == null or not (bsrc.definition is CardDefinition):
			continue
		for ba in (bsrc.definition as CardDefinition).abilities:
			var bab := ba as Ability
			if bab == null or bab.kind != &"STATIC" or not bab.speaks(bsrc, "no_counters"):
				continue
			var ban: Dictionary = bab.static_spec["no_counters"]
			if str(ban.get("counter", counter)) == counter and Query._matches(obj, bsrc, ban.get("query", {}) as Dictionary):
				return true
	return false


## Statics of permanents on the battlefield under `key` (with a cheap text pre-filter): [[source, spec], ...].
func _replacement_statics(key: String, words: Array) -> Array:
	var out: Array = []
	var bfz: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bfz == null:
		return out
	for boid in bfz.sources():
		var bsrc: GameObject = state.objects.get(boid)
		if bsrc == null or not (bsrc.definition is CardDefinition):
			continue
		var low := (bsrc.definition as CardDefinition).oracle_text.to_lower()
		var hit := false
		for w in words:
			if low.contains(str(w)):
				hit = true
		if not hit:
			continue
		for ba in (layers.abilities_for(state, bsrc) if layers != null else (bsrc.definition as CardDefinition).abilities):
			var bab := ba as Ability
			if bab != null and bab.kind == &"STATIC" and bab.speaks(bsrc, key):
				out.append([bsrc, bab.static_spec[key]])
	return out


## CR 614.1a / 616.1: how many tokens are made when an effect would create `n` tokens under `controller_id`'s control, after
## replacement statics: Doubling Season, Anointed Procession, Parallel Lives (creature tokens), Primal Vigor (anyone's),
## Ojer Taq (three times). Each applies once; the order doesn't matter for multipliers.
func tokens_to_create(controller_id: int, is_creature: bool, n: int) -> int:
	var total := n
	if n <= 0:
		return total
	for pair in _replacement_statics("token_mult", ["token"]):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if bool(spec.get("yours", true)) and src.controller_id != controller_id:
			continue
		if bool(spec.get("creature_only", false)) and not is_creature:
			continue
		total *= int(spec.get("factor", 2))
	return total


## CR 614.1a / 616.1: how many `counter_name` counters are put on `obj` when an effect would put `n` (n > 0) there, after
## replacement statics: Doubling Season (any counters on a permanent you control), Corpsejack Menace and Branching Evolution
## (twice, +1/+1 on your creatures), Primal Vigor (anyone's creatures), Hardened Scales (that many plus one). The affected
## controller orders them (CR 616.1); the "plus" ones are applied first, which gives the most counters.
func counters_to_put(obj: GameObject, counter_name: String, n: int, by: int = -1) -> int:
	if obj == null or n <= 0:
		return n
	var plus := 0
	var factor := 1
	var halves := 0
	for pair in _replacement_statics("counter_repl", ["counter"]):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if bool(spec.get("yours", true)) and src.controller_id != obj.controller_id or bool(spec.get("only_players", false)):
			continue
		## ("If one or more +1/+1 counters would be put on ~, ...")
		if str(spec.get("on", "")) == "self" and src != obj:
			continue
		## ("If you would put one or more counters on ...": you, not a spell or ability an opponent controls)
		var hand := by if by >= 0 else (Events.acting(self) if Events.acting(self) >= 0 else obj.controller_id)
		if bool(spec.get("by_you", false)) and hand != src.controller_id or bool(spec.get("by_foe", false)) and hand == src.controller_id:
			continue
		if bool(spec.get("modular", false)) and not _modular_now():
			continue
		if spec.has("query") and not Query._matches(obj, src, spec["query"]):
			continue
		var only := str(spec.get("counter", ""))
		if only != "" and only != counter_name:
			continue
		if str(spec.get("on", "permanent")) == "creature" and not is_creature_now(obj):
			continue
		plus += int(spec.get("plus", 0))
		factor *= int(spec.get("factor", 1))
		halves += 1 if bool(spec.get("halve", false)) else 0
	var out := (maxi(0, n + plus) * factor) >> halves
	## "~ can't have more than seven dream counters on it."
	if obj.definition is CardDefinition:
		var cap: Variant = KeywordRules.static_of(obj.definition as CardDefinition, "counter_cap", null)
		if cap is Dictionary and str((cap as Dictionary)["name"]) == counter_name:
			out = clampi(int((cap as Dictionary)["n"]) - int(obj.counters.get(counter_name, 0)), 0, out)
	return out


## Whether what's resolving is a modular triggered ability (Zabaz, the Glimmerwasp).
func _modular_now() -> bool:
	if state.acting.is_empty() or not (state.acting.back() is StackEntry):
		return false
	return (state.acting.back() as StackEntry).effects.any(func(fx: Variant) -> bool: return fx is AbilityEffect and bool((fx as AbilityEffect).params.get("modular", false)))


## How many counters a player gets when `n` would be put on them by player `by` ("If you would put one or more counters on a permanent or player,
## put twice that many of each of those kinds of counters on that permanent or player instead.")
func counters_for(player_id: int, n: int, by: int) -> int:
	if n <= 0 or player_id < 0:
		return maxi(0, n)
	var plus := 0
	var factor := 1
	var halves := 0
	for pair in _replacement_statics("counter_repl", ["counter"]):
		var spec: Dictionary = pair[1]
		var yours := (pair[0] as GameObject).controller_id == by
		## ("on a creature or planeswalker you control or on yourself": YOU)
		var whom := str(spec.get("players", "false"))
		if whom == "false" or whom == "YOU" and (pair[0] as GameObject).controller_id != player_id or bool(spec.get("by_you", false)) and not yours or bool(spec.get("by_foe", false)) and yours:
			continue
		plus += int(spec.get("plus", 0))
		factor *= int(spec.get("factor", 1))
		halves += 1 if bool(spec.get("halve", false)) else 0
	return ((n + plus) * factor) >> halves


## A player gets poison, rad, experience or energy counters, as many as the rules above make of it ("whenever you put one or more counters on a
## permanent or player": `by` puts them). Returns how many it were.
func give_player_counters(player_id: int, what: String, n: int, by: int) -> int:
	var k := counters_for(player_id, n, by)
	## "If you would get one or more poison counters, instead you get one poison counter and you can't get additional poison counters this turn."
	if what == "poison" and k > 0:
		if int(state.turn_marks.get("no_poison_%d" % player_id, -1)) == state.turn_number:
			return 0
		if RuleWords.standing(state, "one_poison").any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == player_id):
			state.turn_marks["no_poison_%d" % player_id] = state.turn_number
			k = 1
	if k <= 0:
		return 0
	var p := state.players[player_id]
	match what:
		"poison":
			p.poison += k
		"rad":
			p.rad += k
		"experience":
			p.experience += k
		"energy":
			p.energy += k
	Events.tell(self, "EV_COUNTERS", {"player": by, "players": [player_id], "objs": [], "n": k, "name": what})
	return k


## Puts `n` counters named `counter_name` on `obj`, through the replacement statics above (and "can't have counters put on
## it"). Returns how many were put. `by`: the player who puts them there, when it's no spell's or ability's doing.
func add_counters(obj: GameObject, counter_name: String, n: int, by: int = -1) -> int:
	if obj == null or n <= 0 or counters_prevented(obj, counter_name):
		return 0
	var k := counters_to_put(obj, counter_name, n, by) if obj.zone == EngineEnums.ZoneId.BATTLEFIELD else n
	if k <= 0:
		return 0
	obj.counters[counter_name] = int(obj.counters.get(counter_name, 0)) + k
	## (a flying counter put on a creature that lost all abilities gives it flying)
	if k > 0 and counter_name in LayerManager.COUNTER_KEYWORDS:
		(obj.marks.get_or_add("counter_at", {}) as Dictionary)[counter_name] = state.next_timestamp
		state.next_timestamp += 1
	Events.counters_put(self, obj, counter_name, k, by)
	return k


## Pithing Needle / Phyrexian Revoker: "Activated abilities of sources with the chosen name can't be activated [unless they're
## mana abilities]." A static {"cant_activate": query, "mana_too": bool} on a permanent locks the matching sources.
func activation_locked(obj: GameObject, is_mana: bool, ab: Ability = null) -> bool:
	var bfz: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bfz == null or obj == null:
		return false
	if Bans.forbids_activate(self, obj.controller_id, obj, ab, is_mana) or int(obj.marks.get("no_activate_turn", -1)) == state.turn_number:
		return true
	## (detained, turned to stone ...: said by an effect that lasts)
	if obj.zone == EngineEnums.ZoneId.BATTLEFIELD and has_keyword(obj, "Can't activate abilities"):
		return true
	## "Enchanted creature ... its activated abilities can't be activated" (Arrest): an Aura on it.
	if layers != null:
		for spec in layers.attached_specs(state, obj, "no_activate"):
			## ("its activated abilities with {T} in their costs can't be activated")
			if bool(((spec as Dictionary)["no_activate"] as Dictionary).get("tap_only", false)) and not (ab != null and ab.has_tap_cost()):
				continue
			if not is_mana or bool(((spec as Dictionary)["no_activate"] as Dictionary).get("mana_too", true)):
				return true
	for boid in bfz.sources():
		var bsrc: GameObject = state.objects.get(boid)
		if bsrc == null or not (bsrc.definition is CardDefinition):
			continue
		for ba in (bsrc.definition as CardDefinition).abilities:
			var bab := ba as Ability
			if bab == null or bab.kind != &"STATIC" or not bab.speaks(bsrc, "cant_activate"):
				continue
			if is_mana and not bool(bab.static_spec.get("mana_too", false)):
				continue
			if bool(bab.static_spec.get("tap_only", false)) and not (ab != null and ab.has_tap_cost()):
				continue
			if Query._matches(obj, bsrc, bab.static_spec["cant_activate"] as Dictionary):
				return true
	return false


## "You can't cast ~ unless an opponent lost life this turn" (Rakdos, Lord of Riots).
func _cast_forbidden(obj: GameObject) -> bool:
	if not (obj.definition is CardDefinition):
		return false
	## "Each player can't cast more than one spell each turn." (Rule of Law, Eidolon of Rhetoric): one already cast this turn.
	if obj.controller_id >= 0 and obj.controller_id < state.players.size() and state.players[obj.controller_id].spells_this_turn.size() >= 1 \
			and _battlefield_text_has("each player can't cast more than one spell each turn"):
		return true
	if Bans.forbids_cast(self, obj.controller_id, obj):
		return true
	if obj.zone == EngineEnums.ZoneId.GRAVEYARD and yard_shut(obj.controller_id):
		return true
	## A legendary instant or sorcery is cast only by someone who controls a legendary creature or planeswalker (CR 205.4e).
	var line := (obj.definition as CardDefinition).type_line
	if line.begins_with("Legendary") and (line.contains("Instant") or line.contains("Sorcery")) \
			and Query.count_objects(state, obj, {"legendary": true, "type_any": ["creature", "planeswalker"], "controller_id": obj.controller_id}) < 1:
		return true
	for a in (obj.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("cast_condition") and not layers.condition_met(state, obj, ab.static_spec["cast_condition"]):
			return true
	## "Your opponents can't cast spells with even mana values." (Void Winnower)
	var bfz: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bfz != null:
		for boid in bfz.sources():
			var bsrc: GameObject = state.objects.get(boid)
			if bsrc == null or not (bsrc.definition is CardDefinition):
				continue
			for ba in (bsrc.definition as CardDefinition).abilities:
				var bab := ba as Ability
				if bab != null and bab.kind == &"STATIC" and bab.speaks(bsrc, "cant_cast") and Query._matches(obj, bsrc, bab.static_spec["cant_cast"] as Dictionary):
					## "... during your turn" (Kutzil): only while the static's controller is the active player.
					if bool(bab.static_spec.get("on_your_turn", false)) and state.active_player_id != bsrc.controller_id:
						continue
					return true
	return false


func _submit_activate_ability(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		r.error = "not in priority"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	var obj: GameObject = state.objects.get(action.object_id)
	var ab: Ability = _ability_on(obj, action.ability_id)
	var in_gy := obj != null and obj.owner_id == action.player_id and (obj.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.HAND]
			or (ab != null and obj.zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND] and works_in(ab, obj.zone)))
	var anyone := ab != null and ab.restrictions.has("ANY_PLAYER")
	if obj == null or (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and not in_gy) or (obj.controller_id != action.player_id and not anyone):
		r.error = "illegal source"
		return r
	if ab == null or not ab.is_activated():
		r.error = "not an activated ability"
		return r
	var why := _activation_reason(obj, ab)
	if why != "LEGAL":
		r.error = why.to_lower().replace("_", " ")
		return r
	_cast_targets = []
	_cast_queries = []
	_act_ability_id = ab.ability_id
	_cast_source = obj.object_id
	process_zone_events()
	_cast_base = (state.stack as MagicStack).size()
	_act_x_wanted = int(action.extra.get("x", -1))
	## "Sacrifice a creature" and other costs that choose: the player's picks, checked as the costs are paid.
	var picks_raw: Variant = action.extra.get("cost_picks", {})
	_act_cost_picks = (picks_raw as Dictionary).duplicate(true) if picks_raw is Dictionary else {}
	if not _act_cost_picks.has("0") and ab.restrictions.any(func(r2: Variant) -> bool: return r2 is Dictionary and (r2 as Dictionary).has("card_cost")):
		_act_cost_picks["0"] = [_card_to_pay(obj, ab)]
	if not ab.targets.is_empty():
		_cast_queries = TargetingManager.TargetGroups.open(ab.targets, func(n: Variant) -> int: return amount_now(obj, n))
		if not _fill_empty_slots():
			state.mode = EngineEnums.EngineMode.CASTING
			state.awaiting = {player_id = action.player_id, type = &"targets", source_id = obj.object_id}
			state.passed_since_action.clear()
			r.ok = true
			return r
	return _begin_ability_payment(action.player_id, obj, ab, action.extra)


func _legal_activated(player_id: int) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	var sources: Array = bf.object_ids.duplicate()
	## Cards in your graveyard with an ability that works there (CR 113.6k).
	var gy: Zone = state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, player_id)
	if gy != null:
		for gid in gy.object_ids:
			var g: GameObject = state.objects.get(gid)
			if g != null and g.definition is CardDefinition and (g.definition as CardDefinition).oracle_text.contains("graveyard"):
				sources.append(gid)
	## Cards in your hand with an ability that works there ("{1}{G}, Discard ~: ...", channel, forecast).
	for hid in state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id).object_ids:
		var h: GameObject = state.objects.get(hid)
		if h != null and h.definition is CardDefinition and (h.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return a is Ability and (a as Ability).restrictions.has("FROM_HAND")):
			sources.append(hid)
	## Your cards in exile and the command zone with an ability that works there (Torrent Elemental, Derevi).
	for place in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.COMMAND]:
		var far: Zone = state.zones.get_zone(place, player_id)
		for fid in (far.object_ids if far != null else []):
			var f: GameObject = state.objects.get(fid)
			if f != null and f.owner_id == player_id and not f.face_down and f.definition is CardDefinition and (f.definition as CardDefinition).abilities.any(func(a: Variant) -> bool:
					return a is Ability and ((a as Ability).restrictions.has("FROM_EXILE") or (a as Ability).restrictions.has("FROM_COMMAND"))):
				sources.append(fid)
	## (an emblem with an ability to activate, CR 114.4)
	for eid in bf.emblem_ids:
		var em: GameObject = state.objects.get(eid)
		if em != null and em.controller_id == player_id and em.zone == EngineEnums.ZoneId.COMMAND:
			sources.append(eid)
	for oid in sources:
		var obj: GameObject = state.objects.get(oid)
		if obj == null:
			continue
		var mine := obj.controller_id == player_id
		## (another player's permanent: only "Any player may activate this ability", CR 602.2)
		if not mine and not (obj.definition is CardDefinition and ((obj.definition as CardDefinition).oracle_text.contains("Any player may activate")
				or (obj.definition as CardDefinition).oracle_text.contains("Only your opponents may activate")
				or (obj.definition as CardDefinition).oracle_text.contains("to ignore this effect"))):
			continue
		for a in _active_abilities(obj):
			var ab := a as Ability
			if ab == null or not ab.is_activated():
				continue
			if not mine and not ab.restrictions.has("ANY_PLAYER"):
				continue
			if _activation_reason(obj, ab) != "LEGAL":
				continue
			var act := GameAction.new()
			act.kind = GameAction.Kind.ACTIVATE_ABILITY
			act.player_id = player_id
			act.object_id = obj.object_id
			act.ability_id = ab.ability_id
			out.append(act)
	return out


## CR 302.6 and 602.5a: summoning sickness stops a tap or untap symbol in the cost.
## It does not turn off the rest of a creature's activated abilities. Haste (702.10) removes it.
func summoning_sickness_blocks(obj: GameObject, ab: Ability) -> bool:
	if obj == null or ab == null:
		return false
	if not ab.uses_tap_symbol_cost():
		return false
	if not _is_creature_now(obj):
		return false
	if not obj.summoned_this_turn:
		return false
	if _has_haste(obj):
		return false
	## "You may activate abilities of creatures you control as though those creatures had haste."
	## ("... of other creatures you control ...")
	return not RuleWords.standing(state, "quick_acts").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id == obj.controller_id and not (str(p[1]["quick_acts"]) == "OTHERS" and p[0] == obj))


func _has_haste(obj: GameObject) -> bool:
	return has_keyword(obj, "Haste")


## Current keywords (after continuous effects) when layers exist, printed keywords otherwise.
func has_keyword(obj: GameObject, keyword: String) -> bool:
	if obj == null:
		return false
	## "Instant and sorcery spells you control have lifelink."
	## ("That spell gains deathtouch and lifelink.", "Those spells gain wither.")
	if obj.zone == EngineEnums.ZoneId.STACK and (obj.marks.get("stack_kw", []) as Array).has(keyword.to_lower()):
		return true
	if obj.zone == EngineEnums.ZoneId.STACK and keyword in ["Lifelink", "Deathtouch"]:
		for pair in RuleWords.standing(state, "spells_have"):
			var given: Dictionary = pair[1]["spells_have"]
			if str(given["keyword"]) == keyword.to_lower() and (str((given["spell"] as Dictionary).get("who", "ANY")) != "YOU" or obj.controller_id == (pair[0] as GameObject).controller_id) \
					and KeywordRules.LentKeywords._spell_fits(self, obj, given["spell"], pair[0]):
				return true
	if layers != null:
		return layers.has_keyword(state, obj, keyword)
	if obj.definition is CardDefinition:
		var want := keyword.to_lower()
		for kw in (obj.definition as CardDefinition).keywords:
			if str(kw).to_lower() == want:
				return true
	return false


func is_creature_now(obj: GameObject) -> bool:
	return _is_creature_now(obj)


func toughness_of(obj: GameObject) -> int:
	return _toughness_of(obj)


func _is_creature_now(obj: GameObject) -> bool:
	if obj == null:
		return false
	if layers != null:
		return str(layers.snapshot(state, obj, "type").get("type_line", "")).contains("Creature")
	return obj.definition is CardDefinition and (obj.definition as CardDefinition).is_creature()


func _active_abilities(obj: GameObject) -> Array:
	if obj == null:
		return []
	if layers != null:
		return _with_tolls(obj, layers.abilities_for(state, obj))
	if not (obj.definition is CardDefinition):
		return []
	var out: Array = []
	for a in (obj.definition as CardDefinition).abilities:
		if a is Ability and not (a as Ability).granted:
			out.append(a)
	return out


## 'Activated abilities of nontoken Rebels cost an additional "Sacrifice a land" to activate.' (CR 118.8): each of them with that cost added.
func _with_tolls(obj: GameObject, list: Array) -> Array:
	if list.is_empty():
		return list
	var out := list
	for sid in _ability_cost_changers():
		var src: GameObject = state.objects.get(sid)
		if src == null or src.phased_out or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var rule := a as Ability
			if rule == null or rule.kind != &"STATIC" or not rule.speaks(src, "act_cost") or not (rule.static_spec["act_cost"] as Dictionary).has("also"):
				continue
			var spec: Dictionary = rule.static_spec["act_cost"]
			var pip := str((spec["also"] as Dictionary).get("per_pip", ""))
			if (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and pip == "") or not Query._matches(obj, src, spec.get("of", {})) or layers.loses_abilities(state, src):
				continue
			var dearer: Array = []
			for raw in out:
				var ab := raw as Ability
				## ("for each black mana symbol in their activation costs")
				var owed: int = KeywordRules.CastCosts.pips("".join(PackedStringArray(ab.costs.map(func(c: Variant) -> String: return str((c as AbilityCost).mana)))), pip) if ab != null and pip != "" else 1
				if ab == null or not (ab.is_activated() or ab.is_mana()) or owed == 0 or (pip != "" and ab.restrictions.has("NO_STACK")):
					dearer.append(raw)
					continue
				var one := LayerManager.copy_ability(ab, str(ab.ability_id))
				var cost := AbilityCost.new()
				cost.kind = &"PART"
				cost.part = spec["also"] if pip == "" else (spec["also"] as Dictionary).merged({"n": owed, "text": "sacrifice %d of them" % owed if owed > 1 else str(spec["also"]["text"])}, true)
				one.costs = one.costs + [cost]
				dearer.append(one)
			out = dearer
	return out


func _ability_on(obj: GameObject, ability_id: StringName) -> Ability:
	if obj == null or ability_id == &"":
		return null
	for a in _active_abilities(obj):
		if a is Ability and (a as Ability).ability_id == ability_id:
			return a
	return null


func _has_cost_kind(ab: Ability, kind: StringName) -> bool:
	for c in ab.costs:
		if c is AbilityCost and (c as AbilityCost).kind == kind:
			return true
	return false


func _activation_reason(obj: GameObject, ab: Ability) -> String:
	if obj == null or ab == null:
		return "NO_ABILITY"
	## CR 113.6k: an ability whose cost or effect moves its card out of the graveyard ("Exile ~ from your graveyard", "Return ~
	## from your graveyard to the battlefield") works only while the card is in its owner's graveyard.
	if ab.restrictions.has("FROM_EXILE") or ab.restrictions.has("FROM_COMMAND"):
		if not works_in(ab, obj.zone):
			return "NOT_IN_EXILE" if ab.restrictions.has("FROM_EXILE") else "NOT_IN_COMMAND_ZONE"
	elif ab.restrictions.has("FROM_GRAVEYARD"):
		if obj.zone != EngineEnums.ZoneId.GRAVEYARD:
			return "NOT_IN_GRAVEYARD"
		if layers.yards_mute(state) >= 0:
			return "NO_ABILITY"
	## Its own card is discarded, exiled or shown from the hand: it works only there (channel CR 702.34, forecast CR 702.57).
	elif ab.restrictions.has("FROM_HAND"):
		if obj.zone != EngineEnums.ZoneId.HAND:
			return "FROM_HAND"
	elif obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return "NOT_BATTLEFIELD"
	var actor := int(state.awaiting.get("player_id", -1))
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		return "NOT_YOUR_PRIORITY"
	if (actor != obj.controller_id and not ab.restrictions.has("ANY_PLAYER")) or (actor == obj.controller_id and ab.restrictions.has("OPPONENTS_ONLY")):
		return "NOT_CONTROLLER"
	## "Only you may activate this ability" (whoever controls it), "Its controller may ... to ignore this effect" (what the Aura is on)
	for rq in ab.restrictions:
		if not rq is Dictionary:
			continue
		if (rq as Dictionary).has("only_seat") and actor != int(rq["only_seat"]):
			return "NOT_CONTROLLER"
		if bool((rq as Dictionary).get("host_seat", false)):
			var worn_by: GameObject = state.objects.get(obj.attached_to)
			if worn_by == null or worn_by.controller_id != actor:
				return "NOT_CONTROLLER"
		## ("Only ~'s owner may activate this ability")
		if bool((rq as Dictionary).get("owner_seat", false)) and obj.owner_id != actor:
			return "NOT_CONTROLLER"
		## ("That player may sacrifice a permanent ... to ignore this effect": the one it holds back now)
		if bool((rq as Dictionary).get("banned_seat", false)) and not Bans.holds_back(self, obj, actor):
			return "NOT_CONTROLLER"
	## "Only the player ~ is attacking may activate this ability"
	if ab.restrictions.any(func(rs: Variant) -> bool: return rs is Dictionary and (rs as Dictionary).has("attacked_only")):
		if not (state.combat is CombatState) or not (state.combat as CombatState).attacker_ids.has(obj.object_id) or AttackTargets.thing(self, obj.object_id) != null \
				or AttackTargets.player_of(self, obj.object_id) != actor:
			return "NOT_ATTACKED"
	## "~ loses this ability and becomes an Aura enchantment"
	if obj.marks.has("as_aura") and ab.effects.any(func(fx) -> bool: return str((fx as AbilityEffect).kind) == "BECOME_AURA"):
		return "NO_ABILITY"
	if ab.restrictions.has("SORCERY_SPEED"):
		if (actor != state.active_player_id or not _is_main_phase() or not _stack_empty()) and not acts_fast(obj, ab, actor):
			return "NOT_SORCERY_SPEED"
	## CR 606.3: one loyalty ability of a permanent per turn, at sorcery speed.
	if ab.restrictions.has("LOYALTY"):
		if (actor != state.active_player_id or not _is_main_phase() or not _stack_empty()) and not acts_fast(obj, ab, actor):
			return "NOT_SORCERY_SPEED"
		if obj.loyalty_turn == state.turn_number and int(obj.marks.get("loyalty_acts", 1)) >= _loyalty_acts(obj):
			return "LOYALTY_USED"

	## Boast (CR 702.142a): only if it attacked this turn, and only once each turn.
	if ab.restrictions.has("BOAST") and (obj.attacked_turn != state.turn_number or (int(obj.marks.get("boast_turn", -1)) == state.turn_number \
			and int(obj.marks.get("boasts", 1)) >= 1 + _more_acts(obj, "boast"))):
		return "NOT_BOASTABLE"
	## Forecast (CR 702.57): only during your upkeep and only once each turn.
	if ab.restrictions.has("FORECAST") and (actor != state.active_player_id or state.step != EngineEnums.Step.UPKEEP or int(obj.marks.get("forecast_turn", -1)) == state.turn_number):
		return "NOT_FORECAST_TIME"
	## Max speed (CR 702.178): only while its controller's speed is 4.
	if ab.restrictions.has("MAX_SPEED") and state.players[obj.controller_id].speed < 4:
		return "NOT_MAX_SPEED"
	var limit := act_limit(obj, ab, actor)
	if limit != "":
		return limit
	for cr in ab.restrictions:
		if cr is Dictionary and (cr as Dictionary).has("cond") and not layers.condition_met(state, obj, (cr as Dictionary)["cond"]):
			return "CONDITION_NOT_MET"
	if ab.restrictions.has("CITYS_BLESSING") and not LayerManager.citys_blessing(state, obj.controller_id):
		return "NO_CITYS_BLESSING"
	if activation_locked(obj, false, ab):
		return "CANT_BE_ACTIVATED"
	for rr in ab.restrictions:
		if rr is Dictionary and (rr as Dictionary).has("min_lands") and Query.count_objects(state, obj, {"controller": "SOURCE_CONTROLLER", "type": "land"}) < int((rr as Dictionary).min_lands):
			return "NOT_ENOUGH_LANDS"
	if ab.has_tap_cost() and obj.tapped:
		return "TAPPED"
	if ab.has_untap_cost() and not obj.tapped:
		return "CANNOT_PAY"
	if summoning_sickness_blocks(obj, ab):
		return "SUMMONING_SICKNESS"
	if costs != null:
		costs.payer = actor
		var payable := costs.can_pay(obj, ab)
		costs.payer = -1
		if not payable:
			return "CANNOT_PAY"
	return "LEGAL"


func _begin_ability_payment(player_id: int, src: GameObject, ab: Ability, extra: Dictionary) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if src == null or ab == null:
		r.error = "illegal source"
		return r
	_payment = ability_mana(src, ab, _cast_targets, player_id)
	_act_ability_id = ab.ability_id
	_act_pid = player_id
	_cast_source = src.object_id
	_life_told = (state.told.get("EV_PAID_LIFE", []) as Array).size() if int(state.told.get("turn", -1)) == state.turn_number else 0
	var act_pool: ManaPool = mana.pool(player_id)
	if act_pool != null:
		act_pool.reset_spent()
		act_pool.only = []
		act_pool.wanted = _mana_asked(player_id)
	_act_x = 0
	_paid_by = []
	if _payment != null and _payment.x > 0:
		## {X} in an activated ability's cost: the player names X (extra.x), else as much as can be paid.
		var per := _payment.x
		var want := int(extra.get("x", _act_x_wanted))
		if x_set_by(src, ab) >= 0:
			want = x_set_by(src, ab)
		_payment.x = 0
		## (the targets were chosen for the X named then)
		if want < 0 and not ab.targets.is_empty():
			want = max_x_of_ability(player_id, src, ab)
		_act_paying = true
		if want < 0 and CostManager.AbilityCosts.counts(ab):
			want = max_x_of_ability(player_id, src, ab)
		_act_x = want if want >= 0 else max_x_for(player_id, _payment, per)
		_act_paying = false
		_payment.name_x(_act_x * per)
	elif CostManager.AbilityCosts.counts(ab):
		## "Sacrifice X lands", "Remove any number of charge counters from ~": the number the player names, else as many as there are.
		var said := int(extra.get("x", _act_x_wanted))
		_act_x = said if said >= 0 else max_x_of_ability(player_id, src, ab)
	if CostManager.AbilityCosts.counts(ab) and not x_choices_of_ability(player_id, src, ab).has(_act_x):
		_call_off_ability(player_id)
		r.error = "cannot pay"
		return r
	## Waterbend (CR 701.67): artifacts and creatures cover the generic mana the mana sources can't.
	var waterbend_n := costs.waterbend_amount(ab)
	if waterbend_n > 0 and _payment != null and not _can_afford_plain(player_id, _payment):
		_payment = kw.cover_waterbend(player_id, src, _payment, waterbend_n)
	elif costs.waterbend_amount(ab, &"CREATURES") > 0 and _payment != null and not _can_afford_plain(player_id, _payment):
		_payment = kw.cover_waterbend(player_id, src, _payment, costs.waterbend_amount(ab, &"CREATURES"), true)
	_act_waterbends = waterbend_n > 0
	if _payment == null or _payment.is_zero():
		_act_paying = false
		return _put_activated_on_stack()
	_act_paying = true
	state.mode = EngineEnums.EngineMode.PAYING_COSTS
	state.awaiting = {player_id = player_id, type = &"pay", source_id = src.object_id}
	state.passed_since_action.clear()
	if bool(extra.get("auto_pay", false)):
		if _auto_finish_payment(player_id):
			return _put_activated_on_stack()
		_call_off_ability(player_id)
		r.error = "cannot pay"
		return r
	r.ok = true
	return r


## The ability being activated is taken back (CR 732.1): nothing was paid.
func _call_off_ability(player_id: int) -> void:
	_act_paying = false
	_act_ability_id = &""
	_payment = null
	_cast_source = 0
	_cast_targets = []
	_cast_queries = []
	priority.give(state, player_id)


## Whether an activated ability works while its card is in that zone: FROM_GRAVEYARD, FROM_HAND, FROM_EXILE ("Put ~ from exile onto the
## battlefield tapped") and FROM_COMMAND ("Put ~ onto the battlefield from the command zone"); on the battlefield when it has none of them.
static func works_in(ab: Ability, zone: int) -> bool:
	var places: Array = []
	for pair in [["FROM_GRAVEYARD", EngineEnums.ZoneId.GRAVEYARD], ["FROM_HAND", EngineEnums.ZoneId.HAND], ["FROM_EXILE", EngineEnums.ZoneId.EXILE],
			["FROM_COMMAND", EngineEnums.ZoneId.COMMAND]]:
		if ab.restrictions.has(pair[0]):
			places.append(pair[1])
	return zone == EngineEnums.ZoneId.BATTLEFIELD if places.is_empty() else places.has(zone)


func _put_activated_on_stack() -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var obj: GameObject = state.objects.get(_cast_source)
	var ab: Ability = _ability_on(obj, _act_ability_id)
	if obj == null or ab == null or (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and not works_in(ab, obj.zone)):
		r.error = "source gone"
		return r
	if _payment != null and not _payment.is_zero():
		r.error = "cost remaining"
		return r
	if summoning_sickness_blocks(obj, ab):
		r.error = "summoning sickness"
		return r
	## (whoever activates it pays for it and controls it, CR 602.2a)
	var player_id := _act_pid if ab.restrictions.has("ANY_PLAYER") else (obj.controller_id if obj.controller_id >= 0 else obj.owner_id)
	costs.payer = player_id
	costs.named = _act_x if CostManager.AbilityCosts.counts(ab) else -1
	if not costs.can_pay(obj, ab):
		costs.payer = -1
		costs.named = -1
		if not CostManager.AbilityCosts.parts_of(ab).is_empty():
			_call_off_ability(player_id)
		r.error = "cannot pay"
		return r
	costs.picks = _act_cost_picks
	var cost_from := state.log.seq()
	costs.pay(obj, ab)
	var cost_used: Array = AbilityExecutor.MoreEffects.moved(self, cost_from) + costs.tapped
	costs.picks = {}
	costs.payer = -1
	costs.named = -1
	_act_cost_picks = {}
	if _act_waterbends:
		_act_waterbends = false
		AbilityExecutor.HemEffects.NookEffects.bent(self, player_id, "WATERBENDS")
	if ab.restrictions.has("LOYALTY"):
		obj.marks["loyalty_acts"] = int(obj.marks.get("loyalty_acts", 1)) + 1 if obj.loyalty_turn == state.turn_number else 1
		obj.loyalty_turn = state.turn_number
		note_fact(player_id, "loyalty")
		note_fact(obj.controller_id, "loyalty")
	if ab.restrictions.has("BOAST"):
		obj.marks["boasts"] = int(obj.marks.get("boasts", 1)) + 1 if int(obj.marks.get("boast_turn", -1)) == state.turn_number else 1
		obj.marks["boast_turn"] = state.turn_number
	if ab.restrictions.has("FORECAST"):
		obj.marks["forecast_turn"] = state.turn_number
	_note_act(obj, ab)
	var entry := StackEntry.new()
	entry.stack_id = state.next_stack_id
	state.next_stack_id += 1
	var act_pool: ManaPool = mana.pool(player_id)
	entry.ctx = {"x": _act_x, "sacrificed_power": int(obj.marks.get("sac_power", 0)), "sacrificed_toughness": int(obj.marks.get("sac_toughness", 0)), "sacrificed_mv": int(obj.marks.get("sac_mv", 0))}
	if act_pool != null and act_pool.spent_total > 0:
		entry.ctx["spent_from"] = act_pool.spent_from.duplicate(true)
		entry.ctx["act_spent"] = act_pool.spent_total
		entry.ctx["act_amounts"] = act_pool.spent_amounts.duplicate()
		entry.ctx["act_colors"] = act_pool.spent_colors.size()
		entry.ctx["act_hues"] = act_pool.spent_colors.keys().map(func(c: Variant) -> String: return str(c))
	## ("if life was paid to activate it, you may pay that much life again"; not what a mana ability cost along the way)
	entry.ctx["life_paid"] = (state.told.get("EV_PAID_LIFE", []) as Array).slice(_life_told).reduce(func(sum: int, w: Dictionary) -> int:
		return sum + (int(w.get("n", 0)) if int(w.get("player", -1)) == player_id and not bool(w.get("for_mana", false)) else 0), 0)
	## ("If a Saproling was sacrificed this way, ...", "the power of the creature tapped this way")
	if not cost_used.is_empty():
		entry.ctx["tally_cost"] = cost_used
	## What it is as its own cost takes it away ("{T}, Sacrifice ~: Destroy each nonland permanent with mana value equal to the number of
	## charge counters on ~"): last-known information (CR 608.2h).
	if not costs.paid.is_empty():
		entry.ctx["cost"] = costs.paid
		entry.ctx["amount"] = int(costs.paid.get("n", 0))
		if costs.paid.has("rolls"):
			entry.ctx["rolls"] = costs.paid.rolls
			entry.ctx["die_result"] = int((costs.paid.rolls as Array)[0])
		## ("Remove all charge counters from ~: It deals that much damage ...")
		if not CostManager.AbilityCosts.counts(ab) and not costs.mana_cost(ab).to_text().contains("X") and _act_x == 0:
			entry.ctx["x"] = int(costs.paid.get("n", 0))
		var part_kinds := CostManager.AbilityCosts.parts_of(ab).map(func(p: Dictionary) -> String: return str(p.kind))
		if part_kinds.has("sacrifice") or part_kinds.has("sac_host"):
			entry.ctx["sac_id"] = int(costs.paid.took)
			entry.ctx["sacrificed_power"] = int(costs.paid.power)
			entry.ctx["sacrificed_toughness"] = int(costs.paid.toughness)
			entry.ctx["sacrificed_mv"] = int(costs.paid.mv)
			entry.ctx["sacrificed"] = int(costs.paid.n)
		if part_kinds.has("mill"):
			entry.ctx["milled"] = (costs.paid.cards as Array).duplicate()
			entry.ctx["milled_cards"] = (costs.paid.cards as Array).map(func(id: int) -> GameObject: return state.objects.get(id))
		if not (costs.paid.exiled as Array).is_empty():
			PlayEffects.paid_with(self, entry, costs.paid.exiled)
			## (they are "exiled with" what has the ability, CR 607.2a: Kylox's Voltstrider casts what it collected as evidence)
			for paid_id in costs.paid.exiled:
				(state.objects[int(paid_id)] as GameObject).marks.get_or_add("exiled_with", obj.object_id)
		## ("if the discarded card was a land", "create a token that's a copy of that card")
		obj.marks["paid_types"] = costs.paid.types
		if not (costs.paid.cards as Array).is_empty():
			entry.ctx["paid_card"] = int(costs.paid.cards[0])
	if ab.has_sacrifice_cost() or _has_cost_kind(ab, &"EXILE_SELF") or CostManager.AbilityCosts._goes_itself(ab):
		entry.ctx["counters"] = obj.counters.duplicate()
		entry.ctx["self_host"] = obj.attached_to
		entry.ctx["self_power"] = power_of(obj)
		entry.ctx["self_toughness"] = toughness_of(obj)
	if obj.marks.has("sac_id"):
		entry.ctx["sac_id"] = int(obj.marks["sac_id"])
	## ("if one or more permanents were sacrificed to activate it")
	entry.ctx["fed"] = ab.has_sacrifice_cost() or int(entry.ctx.get("sac_id", 0)) > 0 or int(entry.ctx.get("sacrificed", 0)) > 0
	obj.marks.erase("sac_id")
	obj.marks.erase("sac_power")
	obj.marks.erase("sac_toughness")
	obj.marks.erase("sac_mv")
	if obj.marks.has("paid_exiles"):
		PlayEffects.paid_with(self, entry, obj.marks["paid_exiles"])
		obj.marks.erase("paid_exiles")
	_act_x = 0
	_paid_by = []
	entry.kind = StackEntry.Kind.ACTIVATED
	entry.object_id = 0
	entry.source_id = obj.object_id
	entry.controller_id = player_id
	entry.ability_id = ab.ability_id
	entry.effects = ab.effects.duplicate()
	entry.target_slots = _cast_queries.duplicate()
	entry.targets = _cast_targets.duplicate()
	_picks_to_come(entry)
	if ab.restrictions.has("NO_STACK"):
		## Ignoring an effect for a while is a special action: it doesn't use the stack (CR 116.2d).
		for now_fx in entry.effects:
			executor._apply(self, entry, obj, now_fx)
		executor._note(self, player_id, "%s ignores %s until end of turn." % [state.players[player_id].name, executor._name_of(self, obj.object_id)])
	else:
		(state.stack as MagicStack).push(entry)
		(state.stack as MagicStack).place_at(entry, _cast_base)
		_mana_acted(player_id, obj, ab, entry, act_pool.spent_specs.duplicate() if act_pool != null else [])
		state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, player_id, {
			object_id = obj.object_id,
			ability_id = str(ab.ability_id),
			stack_id = entry.stack_id,
		})
		DiceEffects.faced(self, entry)
		kw.check_ward(entry)
		if triggers != null:
			triggers.on_ability_activated(self, obj, player_id, entry, ab)
			triggers.check_crime(self, player_id, entry.targets)
	if ab.has_sacrifice_cost():
		state.zones.sacrifice(obj.object_id)
	## "{2}, Exile ~ from your graveyard: Draw a card." (CR 113.6k): the card leaves its graveyard as the cost is paid.
	elif _has_cost_kind(ab, &"EXILE_SELF") and obj.zone == EngineEnums.ZoneId.GRAVEYARD:
		state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
	CostManager.AbilityCosts.leave(self, obj, ab, entry)
	_cast_source = 0
	_payment = null
	_cast_targets = []
	_cast_queries = []
	_act_paying = false
	_act_ability_id = &""
	state.mode = EngineEnums.EngineMode.GIVING_PRIORITY
	state.priority_player_id = player_id
	state.awaiting = {player_id = player_id, type = &"priority"}
	state.passed_since_action.clear()
	r.ok = true
	return r


func _legal_decision(player_id: int) -> Array:
	var out: Array = []
	if state.mode != EngineEnums.EngineMode.AWAITING_DECISION:
		return out
	if int(state.awaiting.get("player_id", -1)) != player_id:
		return out
	if not (state.pending_decision is PlayerDecision):
		return out
	var dec := state.pending_decision as PlayerDecision
	if dec.kind == &"DISTRIBUTE":
		var auto_split := GameAction.new()
		auto_split.kind = GameAction.Kind.SUBMIT_DECISION
		auto_split.player_id = player_id
		auto_split.extra = {split = dec.info.get("default", {})}
		out.append(auto_split)
		return out
	if dec.kind == &"OPTIONAL_YES_NO":
		var yes := GameAction.new()
		yes.kind = GameAction.Kind.SUBMIT_DECISION
		yes.player_id = player_id
		out.append(yes)
		var no := GameAction.new()
		no.kind = GameAction.Kind.DECLINE_DECISION
		no.player_id = player_id
		out.append(no)
		return out
	for cand in dec.candidates:
		var pick := GameAction.new()
		pick.kind = GameAction.Kind.SUBMIT_DECISION
		pick.player_id = player_id
		pick.extra = {choice = cand}
		out.append(pick)
	if dec.optional:
		var decline := GameAction.new()
		decline.kind = GameAction.Kind.DECLINE_DECISION
		decline.player_id = player_id
		out.append(decline)
	return out


## The answer to a DISTRIBUTE question: action.extra.split = {candidate id: amount}. Declining takes the automatic split.
func _submit_distribution(action: GameAction, dec: PlayerDecision, accept: bool) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var split := {}
	var raw: Variant = action.extra.get("split", null) if accept else null
	if raw is Dictionary:
		for k in (raw as Dictionary).keys():
			split[int(str(k))] = int((raw as Dictionary)[k])
	else:
		for k2 in (dec.info.get("default", {}) as Dictionary).keys():
			split[int(str(k2))] = int((dec.info["default"] as Dictionary)[k2])
	var problem := _distribution_problem(dec, split)
	if problem != "":
		r.error = problem
		return r
	for cand in split.keys():
		if int(split[cand]) <= 0:
			split.erase(cand)
	if dec.link.begins_with("combat:"):
		var cs := state.combat as CombatState
		cs.damage_plans[dec.link.substr(7)] = split
		state.pending_decision = null
		state.mode = EngineEnums.EngineMode.GIVING_PRIORITY
		state.awaiting = {player_id = state.active_player_id, type = &"priority"}
		if apply_combat_damage():
			turn.resume_after_combat_damage()
		r.ok = true
		return r
	var stack := state.stack as MagicStack
	var entry: StackEntry = stack.top() if stack != null else null
	if entry == null or entry.stack_id != dec.stack_id:
		r.error = "decision expired"
		return r
	entry.choices[dec.link] = split
	state.pending_decision = null
	finish_top_resolution()
	r.ok = true
	return r


## "" if `split` is a legal way to divide dec.total among the candidates, else why not.
func _distribution_problem(dec: PlayerDecision, split: Dictionary) -> String:
	var sum := 0
	for k in split.keys():
		if not dec.candidates.has(int(k)):
			return "That isn't something to divide damage among."
		if int(split[k]) < 0:
			return "Amounts can't be negative."
		sum += int(split[k])
	if sum != dec.total:
		return "Divide exactly %d (you have %d)." % [dec.total, sum]
	if dec.max_targets > 0:
		var used := 0
		for k3 in split.keys():
			if int(split[k3]) > 0:
				used += 1
		if used > dec.max_targets:
			return "At most %d targets." % dec.max_targets
	if not dec.link.begins_with("combat:"):
		return ""
	## Trample: the player only gets damage once every blocker has lethal damage assigned.
	for k2 in split.keys():
		var info: Dictionary = dec.info.get(str(k2), {})
		if bool(info.get("player", false)) and int(split[k2]) > 0:
			for cand in dec.candidates:
				var ci: Dictionary = dec.info.get(str(cand), {})
				if bool(ci.get("player", false)):
					continue
				if int(split.get(cand, 0)) < int(ci.get("lethal", 0)):
					return "Every blocker needs lethal damage before the player gets any."
	return ""


func _submit_decision(action: GameAction, accept: bool) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.mode != EngineEnums.EngineMode.AWAITING_DECISION:
		r.error = "no decision"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your choice"
		return r
	if not (state.pending_decision is PlayerDecision):
		r.error = "no decision"
		return r
	var dec := state.pending_decision as PlayerDecision
	if dec.kind == &"DISTRIBUTE":
		return _submit_distribution(action, dec, accept)
	## "You may have ~ assign its combat damage as though it weren't blocked." (Thorn Elemental): asked before combat damage.
	if (dec.link.begins_with("combat_unblocked:") or dec.link.begins_with("combat_strikes:") or dec.link.begins_with("combat_martyr:")) and state.combat is CombatState:
		if dec.link.begins_with("combat_martyr:"):
			var took: Dictionary = (state.combat as CombatState).damage_plans[dec.link.trim_prefix("combat_martyr:")]
			if accept:
				(took["took"] as Array).append(int(action.extra.get("choice", 0)))
			took["done"] = not accept
		else:
			(state.combat as CombatState).damage_plans[dec.link.get_slice("ed:", 1) if dec.link.begins_with("combat_unblocked:") else dec.link.get_slice("strikes:", 1)] = \
			accept if dec.link.begins_with("combat_unblocked:") else int(action.extra.get("choice", 0)) if accept else 0
		state.pending_decision = null
		state.mode = EngineEnums.EngineMode.GIVING_PRIORITY
		state.awaiting = {player_id = state.active_player_id, type = &"priority"}
		if apply_combat_damage():
			turn.resume_after_combat_damage()
		r.ok = true
		return r
	if not (state.stack is MagicStack):
		r.error = "no stack"
		return r
	var stack := state.stack as MagicStack
	var entry: StackEntry = stack.top()
	if entry == null or entry.stack_id != dec.stack_id:
		r.error = "decision expired"
		return r
	## (asked by what happens instead of a draw, in the middle of the effect that draws)
	while entry.ctx.get("inner") is StackEntry:
		entry = entry.ctx["inner"]
	var link := dec.link if dec.link != "" else "choice"
	if dec.kind == &"OPTIONAL_YES_NO":
		entry.choices[link] = accept
	elif not accept:
		if not dec.optional:
			r.error = "required choice"
			return r
		entry.choices[link] = false
	else:
		var chosen: Variant = action.extra.get("choice", null)
		if dec.any_name and not dec.candidates.has(chosen):
			chosen = NameEffects.named(self, str(chosen), dec.name_filter)
			if chosen == "":
				r.error = "That isn't a card you can name here."
				return r
		elif not dec.candidates.is_empty() and not dec.candidates.has(chosen):
			r.error = "illegal choice"
			return r
		if chosen == null:
			r.error = "no choice"
			return r
		entry.choices[link] = chosen
	state.pending_decision = null
	finish_top_resolution()
	r.ok = true
	return r


## Temporary selection report. Disable by ignoring the returned text.
## The choices a player makes to pay an activated ability's costs ("Sacrifice a creature": which one), from CostManager.choices:
## [{index, kind, need, candidates, verb}]. Send the picks as GameAction extra {"cost_picks": {str(index): [object ids]}}.
## `pid`: who would use it (whoever does pays for it, CR 602.2a), its controller when left out.
func cost_choices(object_id: int, ability_id: StringName, x: int = 0, pid: int = -1) -> Array:
	var obj: GameObject = state.objects.get(object_id) if state != null else null
	if obj == null or costs == null:
		return []
	costs.payer = pid
	var out := costs.choices(obj, _ability_on(obj, ability_id), x)
	costs.payer = -1
	return out


func activation_report(object_id: int) -> Dictionary:
	var obj: GameObject = state.objects.get(object_id) if state != null else null
	var source_name := "Unknown"
	var sick := false
	var tapped := false
	var rows: Array = []
	if obj != null:
		sick = obj.summoned_this_turn
		tapped = obj.tapped
		if obj.definition is CardDefinition:
			source_name = (obj.definition as CardDefinition).name
		for a in _active_abilities(obj):
			var ab := a as Ability
			if ab == null or not ab.is_activated():
				continue
			var cond := _resolution_condition(obj, ab)
			var reason := _activation_reason(obj, ab)
			var mana_cost := ability_mana(obj, ab) if costs != null else ManaCost.new()
			var pool: ManaPool = mana.pool(obj.controller_id) if mana != null else null
			rows.append({
				ability_id = str(ab.ability_id),
				type = "ACTIVATED",
				cost = _cost_text(ab),
				requires_tap = ab.uses_tap_symbol_cost(),
				mana_available = pool == null or pool.can_pay(mana_cost),
				condition = str(cond.get("text", "â")),
				condition_result = bool(cond.get("result", true)),
				can_activate = reason == "LEGAL",
				reason = reason,
			})
	var lines: PackedStringArray = PackedStringArray()
	lines.append("=== ABILITY DEBUG ===")
	lines.append("Source:")
	lines.append(source_name)
	lines.append("Summoning Sick:")
	lines.append("TRUE" if sick else "FALSE")
	lines.append("Tapped:")
	lines.append("TRUE" if tapped else "FALSE")
	lines.append("Abilities Found:")
	lines.append(str(rows.size()))
	var n := 1
	for row in rows:
		var info: Dictionary = row
		if n > 1:
			lines.append("")
		lines.append("ABILITY %d" % n)
		lines.append("Type:")
		lines.append(str(info.get("type", "ACTIVATED")))
		lines.append("Cost:")
		lines.append(str(info.get("cost", "")))
		lines.append("Requires Tap:")
		lines.append("TRUE" if bool(info.get("requires_tap", false)) else "FALSE")
		lines.append("Mana Available:")
		lines.append("TRUE" if bool(info.get("mana_available", false)) else "FALSE")
		lines.append("Condition:")
		lines.append(str(info.get("condition", "â")))
		lines.append("Condition Result:")
		lines.append("TRUE" if bool(info.get("condition_result", false)) else "FALSE")
		lines.append("Can Activate:")
		lines.append("TRUE" if bool(info.get("can_activate", false)) else "FALSE")
		lines.append("Reason:")
		lines.append(str(info.get("reason", "")))
		n += 1
	lines.append("====================")
	return {
		text = "\n".join(lines),
		source = source_name,
		summoning_sick = sick,
		tapped = tapped,
		abilities = rows,
	}


## Oracle text uses the name before the comma for a legendary card.
func _card_subject(card_name: String) -> String:
	var comma := card_name.find(",")
	if comma > 0:
		return card_name.substr(0, comma)
	return card_name


func _cost_text(ab: Ability) -> String:
	if ab == null:
		return ""
	var s := ""
	if ab.has_tap_cost():
		s += "{T}"
	if ab.has_untap_cost():
		s += "{Q}"
	if costs != null:
		s += costs.mana_cost(ab).to_text()
	for p in CostManager.AbilityCosts.parts_of(ab):
		var words := str((p as Dictionary).get("text", ""))
		s += (", " if s != "" else "") + words.left(1).to_upper() + words.substr(1).replace("~", "this card").replace("{e}", "{E}")
	return s


func _resolution_condition(obj: GameObject, ab: Ability) -> Dictionary:
	var source_name := "It"
	if obj != null and obj.definition is CardDefinition:
		source_name = _card_subject((obj.definition as CardDefinition).name)
	for raw in ab.effects:
		if not (raw is AbilityEffect):
			continue
		var fx := raw as AbilityEffect
		if str(fx.kind) != "SET_CHARACTERISTICS":
			continue
		var sub := str(fx.params.get("if_subtype", ""))
		if sub == "":
			continue
		var result := false
		if layers != null and obj != null:
			result = layers.has_subtype(state, obj, sub)
		return {text = "%s is a %s" % [source_name, sub], result = result}
	return {text = "â", result = true}



## Attack costs (CR 508.1h): "creatures can't attack you unless their controller pays {1} for each of them" (Archangel of Tithes
## while untapped, Propaganda). Attackers the player can't afford stay home; the rest are paid for as they are declared. Nobody has to pay
## for a creature that only attacks because it must (`picked`: the ones the player chose; CR 508.1d).
## Set while the targets of a triggered ability are being looked up (Peace Talks only stops spells and activated abilities).
var picks_for_trigger: bool = false


func hushed() -> bool:
	return state.turn_number - state.hush <= 1 and not picks_for_trigger


## The creatures being declared as attackers or blockers right now (what a cost like Hollow Warrior's can't tap).
var _declaring: Array = []


func busy_in_combat(oid: int) -> bool:
	if _declaring.has(oid):
		return true
	var cs := state.combat as CombatState
	return cs != null and (cs.attacker_ids.has(oid) or cs.blockers.values().any(func(b: Variant) -> bool: return b is Array and (b as Array).has(oid)))


func _pay_attack_tax(pid: int, ids: Array, requested_defender: int, assigned: Dictionary, use_map: bool, picked: Array, aims: Dictionary = {}) -> Array:
	var kept: Array = []
	var bill := {}
	for raw in ids:
		var oid := int(raw)
		var defender := int(assigned[oid]) if use_map and assigned.has(oid) else requested_defender
		var owed := CombatRules.toll(self, state.objects.get(oid), "attack", defender, null, false, state.objects.get(int(aims.get(oid, 0))))
		if not owed.is_empty():
			var next := _bill_with(bill, owed)
			if not picked.has(oid) or not _can_pay_bill(pid, next):
				continue
			bill = next
		kept.append(raw)
	_pay_bill(pid, bill, "attack")
	return kept


## What it costs to have `blocker_id` block that attacker; `again` when it already blocks another.
func _block_toll(blocker_id: int, attacker_id: int, again: bool = false) -> Dictionary:
	var blocker: GameObject = state.objects.get(blocker_id)
	var attacker: GameObject = state.objects.get(attacker_id)
	if blocker == null or attacker == null:
		return {}
	return _bill_with(CombatRules.toll(self, blocker, "block", attacker.controller_id, attacker, again), CombatRules.toll(self, attacker, "blocked", blocker.controller_id, blocker))


func _bill_with(bill: Dictionary, owed: Dictionary) -> Dictionary:
	if bill.is_empty() or owed.is_empty():
		return owed if bill.is_empty() else bill
	var sum := {"mana": str(bill["mana"]) + str(owed["mana"]), "life": int(bill["life"]) + int(owed["life"])}
	if bill.has("sac") or owed.has("sac"):
		sum["sac"] = (bill.get("sac", []) as Array) + (owed.get("sac", []) as Array)
	return sum


func _can_pay_bill(pid: int, bill: Dictionary) -> bool:
	if bill.has("sac") and CombatRules.sacrifices(self, pid, bill["sac"]).is_empty():
		return false
	return bill.is_empty() or ((str(bill["mana"]) == "" or can_afford(pid, ManaCost.parse(str(bill["mana"])))) and state.players[pid].can_pay(int(bill["life"])))


func _pay_bill(pid: int, bill: Dictionary, what: String) -> void:
	if bill.is_empty():
		return
	var paid: Array = []
	if str(bill["mana"]) != "":
		pay_now(pid, ManaCost.parse(str(bill["mana"])))
		paid.append(ManaCost.parse(str(bill["mana"])).to_text())
	if int(bill["life"]) > 0:
		pay_life(pid, int(bill["life"]))
		paid.append("%d life" % int(bill["life"]))
	if bill.has("sac"):
		## ("... unless you return an enchantment you control to its owner's hand")
		var backs: Array = []
		var taps: Array = []
		for price in bill["sac"]:
			for _i in int(price["n"]):
				backs.append(bool((price as Dictionary).get("back", false)))
				taps.append(bool((price as Dictionary).get("tap", false)))
		var gone: Array = CombatRules.sacrifices(self, pid, bill["sac"])
		for i in gone.size():
			var given: GameObject = state.objects[int(gone[i])]
			paid.append(str((given.definition as CardDefinition).name))
			if bool(taps[i]):
				given.tapped = true
			elif bool(backs[i]):
				state.zones.move(given.object_id, EngineEnums.ZoneId.HAND, given.owner_id)
			else:
				state.zones.sacrifice(given.object_id)
	state.log.append(EngineEnums.EventType.NOTE, pid, {"text": "Paid %s to %s." % [" and ".join(PackedStringArray(paid)), what]})


## Whether a creature must attack if able: its own line "~ attacks each combat if able", or a static of a permanent that gives it.
func _must_attack(obj: GameObject) -> bool:
	if obj == null or not (obj.definition is CardDefinition):
		return false
	## "~ attacks each combat if able.", "Target creature attacks this turn if able"
	if CombatRules.must(self, obj, "attack"):
		return true
	## "Target creature attacks during its controller's next combat phase if able."
	if obj.marks.has("attack_next") and state.active_player_id == obj.controller_id:
		return true
	## "Enchanted creature attacks each combat if able." (Lust for War)
	if layers != null and not layers.attached_specs(state, obj, "must_attack").is_empty():
		return true
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			## (an Aura's or Equipment's "attacks each combat if able" is only for what it's attached to: attached_specs above)
			if ab != null and ab.kind == &"STATIC" and ab.speaks(src, "must_attack") and not (str(ab.static_spec.get("scope", "")) in ["ENCHANTED", "EQUIPPED"]) \
					and Query._matches(obj, src, ab.static_spec.get("query", {})):
				return true
	return false


## "~ can't block or be blocked by <group>" on `obj` keeps it away from `other`.
func _block_limited(obj: GameObject, other: GameObject) -> bool:
	if not (obj.definition is CardDefinition) or (layers != null and layers.loses_abilities(state, obj)):
		return false
	for a in (obj.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab != null and ab.kind == &"STATIC" and ab.speaks(obj, "block_limit") and Query._matches(other, obj, ab.static_spec["block_limit"]):
			return true
	return false


## Statics that stop a group of attackers being blocked by a group of blockers (Graaz: Juggernauts can't be blocked by Walls).
func _static_block_allows(attacker: GameObject, blocker: GameObject) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return true
	for oid in bf.sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or not (src.definition is CardDefinition):
			continue
		for a in (src.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "cant_be_blocked_by_group"):
				continue
			var spec: Dictionary = ab.static_spec["cant_be_blocked_by_group"]
			if Query._matches(attacker, src, spec.get("query", {})) and Query._matches(blocker, src, spec.get("by", {})):
				return false
	return true


const TapMana := preload("res://engine/mana/tap_mana.gd")


## Whether the player controls a "whenever you tap a land for mana, add one mana of any type that land produced" permanent.
func _has_land_mana_doubler(pid: int) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "extra_land_mana"):
				return true
	return false



## A line printed on the permanent (lower case, name as "~"), e.g. "~ must be blocked if able."
func _printed_line(obj: GameObject, fragment: String) -> bool:
	return obj != null and obj.definition is CardDefinition and text_works(obj) and plain_text(obj.definition as CardDefinition).contains(fragment)


static var _plain_texts: Dictionary = {}


## The rules text in lower case with the card called "~" and "it", whatever it calls itself ("Wolverine", "his").
static func plain_text(def: CardDefinition) -> String:
	var id := def.get_instance_id()
	if not _plain_texts.has(id) or str(_plain_texts[id][0]) != def.oracle_text:
		_plain_texts[id] = [def.oracle_text, OracleIr.normalize(def).to_lower()]
	return str(_plain_texts[id][1])


## "~ can't attack or block alone." / "~ can't attack alone." / "~ can't block alone."
func _printed_alone_rule(obj: GameObject, attacking: bool) -> bool:
	return CombatRules.has(self, obj, "not_lone_attacker" if attacking else "not_lone_blocker")


## Object ids of the untapped creatures a player controls.
func _creature_ids_of(player_id: int) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o != null and o.controller_id == player_id and _is_creature_now(o) and (not o.tapped or CombatRules.has(self, o, "block_tapped")):
			out.append(int(oid))
	return out


## A permanent anywhere on the battlefield whose printed text contains `fragment` ("damage can't be prevented").
func _battlefield_text_has(fragment: String) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o != null and o.definition is CardDefinition and (o.definition as CardDefinition).oracle_text.to_lower().contains(fragment) and text_works(o):
			return true
	return false


## Whether what is printed on that permanent counts now: not while it's face down, phased out or without abilities.
func text_works(o: GameObject) -> bool:
	return not o.face_down and not o.phased_out and not (layers != null and layers.loses_abilities(state, o))


## How many more attackers than one this creature can block: 1 for "can block an additional creature each combat",
## effectively unlimited for "can block any number of creatures".
func _extra_blocks(obj: GameObject) -> int:
	if obj == null:
		return 0
	## "~ can block any number of creatures this turn" / "... an additional creature this turn" (an effect, marked for the turn)
	if int(obj.marks.get("block_any_turn", -1)) == state.turn_number:
		return 99
	return CombatRules.more_blocks(self, obj) + (1 if int(obj.marks.get("block_extra_turn", -1)) == state.turn_number else 0) \
			+ (2 if int(obj.marks.get("block_extra2_turn", -1)) == state.turn_number else 0)