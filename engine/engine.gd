class_name RulesEngine
extends RefCounted

const Bans = preload("res://engine/priority/bans.gd")
const NameEffects = preload("res://engine/abilities/name_effects.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const AttachEffects = preload("res://engine/abilities/attach_effects.gd")
const CombatRules = preload("res://engine/combat/combat_rules.gd")
const RuleWords = preload("res://engine/cards/rule_words.gd")
const InsteadRules = preload("res://engine/replacement/instead_rules.gd")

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
## Seats whose player answers choices on screen (targets of effects, discards, hideaway ...). Others are automatic.
var interactive_seats: Array = []
## Log position up to which zone changes have been checked for enters-the-battlefield triggers.
var _zone_seq: int = 0
var _payment: ManaCost
var _cast_queries: Array = []
var _cast_targets: Array = []
var _cast_from_command: bool = false
## Seats that click their library to take the draw-step card (CR 504.1). Others draw automatically.
var manual_draw_seats: Array = []
var _act_ability_id: StringName = &""
var _act_paying: bool = false
## The player's picks for the activated ability's choosing costs (GameAction extra "cost_picks", see CostManager.picks).
var _act_cost_picks: Dictionary = {}
## The spell or ability whose cost is being checked or paid: spend-restricted mana ("only to cast a Dinosaur spell")
## is usable only toward it. `_afford_ctx` covers the "could I pay for it?" questions asked before casting.
var _afford_ctx: GameObject = null
var _afford_is_ability: bool = false
var _act_x: int = 0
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
		state.players.append(p)
		state.land_played[i] = false
	state.zones = ZoneManager.new()
	state.zones.bind(state)
	state.zones.setup(rules.player_count)
	state.zones.lki_fn = Callable(self, "_lki")
	state.zones.instead_fn = Callable(self, "_after_instead")
	state.zones.counter_fn = Callable(self, "counters_to_put")
	state.zones.amount_fn = Callable(self, "amount_now")
	state.zones.shuffle_fn = Callable(self, "shuffle_library")
	state.zones.sacrifice_fn = Callable(self, "can_be_sacrificed")
	state.zones.untap_fn = Callable(self, "can_untap")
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
			if yo != null and _is_land(yo) and not PlayEffects.allowed(self, player_id, yo).is_empty():
				out.append(_card_action(GameAction.Kind.PLAY_LAND, player_id, yo))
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
		if not play_from_top_permissions(player_id, "play_from_graveyard").is_empty():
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
	out.append_array(_legal_back_faces(player_id))
	out = out.filter(func(la) -> bool: return (la as GameAction).kind != GameAction.Kind.PLAY_LAND or not Bans.forbids_land(self, player_id, state.objects.get((la as GameAction).object_id)))
	out.append_array(_legal_mana_abilities(player_id))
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
	if _cast_forbidden(obj):
		return
	if obj.zone == EngineEnums.ZoneId.LIBRARY and not can_play_from_top(player_id, obj):
		return
	if obj.zone == EngineEnums.ZoneId.EXILE and not can_play_from_exile(player_id, obj):
		## Foretold, plotted, warped and airbent cards are cast from exile in their own mode.
		if obj.exile_cast != "" and obj.owner_id == player_id:
			for xo in kw.face_options(player_id, obj):
				if kw.timing_ok(player_id, obj, str((xo.extra as Dictionary).get("mode", ""))):
					out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, xo.extra))
		return
	if not kw.timing_ok(player_id, obj, ""):
		## Offering and sneak have their own timing.
		for so in kw.face_options(player_id, obj):
			var sm := str((so.extra as Dictionary).get("mode", ""))
			if sm != "" and kw.timing_ok(player_id, obj, sm):
				out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj, so.extra))
		return
	## CR 601.2c: a spell that needs a target can't be cast when there is nothing legal to target.
	if not _missing_required_target(obj):
		out.append(_card_action(GameAction.Kind.CAST_SPELL, player_id, obj))


func _offer_graveyard_casts(player_id: int, obj: GameObject, out: Array) -> void:
	if not kw.timing_ok(player_id, obj, ""):
		return
	var was := obj.controller_id
	obj.controller_id = player_id
	for opt in kw.face_options(player_id, obj):
		if (opt.extra as Dictionary).is_empty() and _missing_required_target(obj):
			continue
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
		var otext := (o.definition as CardDefinition).oracle_text.to_lower()
		## "Players have no maximum hand size." (Price of Knowledge, Spellbook-style for everyone) from any permanent.
		if otext.contains("players have no maximum hand size") or otext.contains("each player has no maximum hand size"):
			return 1000000
		if o.controller_id == player_id and otext.contains("you have no maximum hand size"):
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
					or not layers.condition_met(state, so, ab.static_spec.get("condition", {})):
				continue
			if hs.has("none"):
				return 1000000
			if hs.has("set"):
				sets = amount_now(so, hs["set"])
			adds += int(hs.get("add", 0))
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
	Events.tell(self, "EV_SEARCH", {"player": player_id, "at": owner if owner >= 0 else player_id})


func shuffle_library(player_id: int) -> void:
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib != null and lib.object_ids.size() > 1:
		state.rng.shuffle(lib.object_ids)
	Events.tell(self, "EV_SHUFFLE", {"player": player_id, "is": {"caused": not state.acting.is_empty()}})


const Events := preload("res://engine/triggers/events.gd")


## A player becomes the monarch (CR 724.1); nothing happens if they are already.
func set_monarch(player_id: int) -> void:
	if state.monarch_id == player_id:
		return
	state.monarch_id = player_id
	Events.tell(self, "EV_MONARCH", {"player": player_id})


func draw_card(player_id: int) -> GameObject:
	var lib: Zone = state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib == null or lib.is_empty():
		return null
	var top_id := int(lib.object_ids[0])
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
		kw.on_drawn(player_id, moved)
	return moved


## The draw step card (CR 504.1), taken when a manual-draw seat clicks its library.
func take_turn_draw(player_id: int) -> GameObject:
	if state == null or not state.draw_pending or state.active_player_id != player_id:
		return null
	state.draw_pending = false
	## Dredge (CR 702.52a) may replace the draw: the question is asked by a draw effect put on the stack and resolved
	## now. The card comes back as null while the game waits for the answer.
	if interactive_seats.has(player_id) and kw != null and not kw.dredge_cards(player_id).is_empty():
		var fx := AbilityEffect.new()
		fx.kind = &"DRAW"
		fx.params = {"n": 1, "who": "CONTROLLER"}
		put_synthetic(null, player_id, [fx], {})
		finish_top_resolution()
		if state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
			return null
		var hand: Zone = state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
		return state.objects.get(int(hand.object_ids.back())) if hand != null and not hand.is_empty() else null
	return draw_card(player_id)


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
	if not has_keyword(spell, "Undaunted"):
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
	var total := _own_discount(player_id, spell) + _affinity(player_id, spell) + _undaunted(player_id, spell) - cost_increase(player_id, spell) + _cost_changes(player_id, spell)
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
func cost_increase(player_id: int, spell: GameObject, mana_out = null) -> int:
	var total := 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null or spell == null:
		return 0
	for oid in bf.sources():
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or not (src.definition as CardDefinition).oracle_text.contains(" more to cast"):
			continue
		for a in (layers.abilities_for(state, src) if layers != null else (src.definition as CardDefinition).abilities):
			var ab := a as Ability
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
			total += int(spec.get("amount", 1))
	return total


## Every other "costs {N} less / more to cast": static cost_change on a permanent, cost_change_self on the spell itself (read by
## OracleIr._cost_change; CR 601.2f). Positive: cheaper.
func _cost_changes(player_id: int, spell: GameObject) -> int:
	var total := 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in (bf.sources() if bf != null else []):
		var src: GameObject = state.objects.get(oid)
		if src == null or src.face_down or not (src.definition is CardDefinition) or not (src.definition as CardDefinition).oracle_text.contains(" to cast"):
			continue
		for a in layers.abilities_for(state, src):
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(src, "cost_change"):
				total += _cost_change_of(ab.static_spec["cost_change"], player_id, spell, src)
	if spell.definition is CardDefinition:
		for a2 in (spell.definition as CardDefinition).abilities:
			var ab2 := a2 as Ability
			if ab2 != null and ab2.kind == &"STATIC" and ab2.speaks(spell, "cost_change_self"):
				total += _cost_change_of(ab2.static_spec["cost_change_self"], player_id, spell, spell)
	return total


## {less, amount, who ANY / YOU / OPPONENT, filter, zones, not_hand, condition, not_casters_turn, nth_words, targets {self} / {query, zone},
## per_target}
func _cost_change_of(spec: Dictionary, player_id: int, spell: GameObject, src: GameObject) -> int:
	var who := str(spec.get("who", "ANY"))
	if (who == "YOU" and player_id != src.controller_id) or (who == "OPPONENT" and player_id == src.controller_id):
		return 0
	var f: Dictionary = spec.get("filter", {})
	if not f.is_empty() and not Query._matches(spell, src, f):
		return 0
	if spec.has("zones") and not (spec["zones"] as Array).any(func(z) -> bool: return Query._zone_id(str(z)) == spell.zone):
		return 0
	if bool(spec.get("not_hand", false)) and spell.zone == EngineEnums.ZoneId.HAND:
		return 0
	if bool(spec.get("not_casters_turn", false)) and state.active_player_id == player_id:
		return 0
	if spec.has("condition") and not layers.condition_met(state, src, spec["condition"]):
		return 0
	## "The first creature spell you cast each turn": no earlier one this turn.
	if spec.has("nth_words"):
		for types in state.players[player_id].spells_this_turn:
			if types is Array and (spec["nth_words"] as Array).all(func(w) -> bool: return (types as Array).has(str(w))):
				return 0
	var less := bool(spec.get("less", true))
	var times := 1
	if spec.has("targets"):
		if not _cost_target_hit(spec["targets"], spell, src, less):
			return 0
	if bool(spec.get("per_target", false)):
		times = 0
		if _cast_source == spell.object_id:
			times = _cast_targets.filter(func(t) -> bool: return int(t) != TargetingManager.NO_TARGET).size()
	var n := maxi(0, amount_now(src, spec.get("amount", 0))) * times
	return n if less else -n


## Whether the spell targets what the cost change asks about. Before its targets are chosen a discount counts if something it could
## target is there (can it be afforded?), a tax doesn't.
func _cost_target_hit(want: Dictionary, spell: GameObject, src: GameObject, less: bool) -> bool:
	var zone := Query._zone_id(str(want.get("zone", "BATTLEFIELD")))
	var chosen := _cast_source == spell.object_id and not _cast_targets.is_empty()
	if not chosen and not less:
		return false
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
func ability_mana(obj: GameObject, ab: Ability, targets: Array = [], pid: int = -1) -> ManaCost:
	return changed_ability_cost(pid if pid >= 0 else obj.controller_id, obj, ability_word(ab), costs.mana_cost(ab), targets, ab)


## The keyword an ability is written with ("Equip {2}", "Exhaust — ..."), lower case, or "".
static func ability_word(ab: Ability) -> String:
	var low := ab.text.to_lower()
	for w in ["equip", "exhaust", "boast", "power-up", "crew", "reconfigure", "channel"]:
		if low.begins_with(w):
			return w
	return ""


## Keyword costs that aren't activated abilities: only "Flashback costs you pay cost {2} less" and the like change them.
const NOT_ABILITIES := ["flashback", "buyback", "dash", "blitz", "morph", "megamorph", "disguise", "foretell", "kicker", "escape", "madness", "evoke", "plot", "warp",
	"overload", "bestow", "suspend"]
var _act_changers_key: Array = []
var _act_changers: Array = []


## Objects on the battlefield with a static that changes what abilities cost (looked up again when anything has happened).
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
			var n2 := _ability_change(spec, pid, obj, src, word, targets, ab)
			more += maxi(0, n2)
			off += maxi(0, -n2)
			if n2 < 0 and bool(spec.get("min_one", false)):
				floor_one = true
	## Power-up (CR 702.193a): reduced by the permanent's mana cost if it entered this turn.
	var entered := ab != null and ab.restrictions.has("POWER_UP") and obj.entered_turn == state.turn_number and obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	if more == 0 and off == 0 and colored == "" and not entered:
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


func _has_target_discount(spell: GameObject) -> bool:
	if spell == null or not (spell.definition is CardDefinition):
		return false
	for a in (spell.definition as CardDefinition).abilities:
		if a is Ability and (a as Ability).kind == &"STATIC" and (a as Ability).speaks(spell, "cost_reduction_if_target"):
			return true
	return false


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


## An amount as it is now ({"expr": ...}, AbilityExecutor._value), from the side of `src`: a target's limit, a cost.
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
	return executor._value(self, e, src, raw)


## The X of a spell or ability (CR 107.3): the one named while it's being cast or activated, else the one it was cast with. For a
## card not being cast yet: the largest that can be paid.
func x_of(src: GameObject) -> int:
	if src == null:
		return 0
	if _cast_source == src.object_id:
		if _act_ability_id != &"":
			var ab := _ability_on(src, _act_ability_id)
			return _act_x_wanted if _act_x_wanted >= 0 else (max_x_of_ability(src.controller_id, src, ab) if ab != null else 0)
		return int(_cast_plan.get("x", src.x_paid))
	if src.zone != EngineEnums.ZoneId.BATTLEFIELD and src.zone != EngineEnums.ZoneId.STACK and src.definition is CardDefinition \
			and (src.definition as CardDefinition).mana_cost.contains("{X}"):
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
	return cost


func _lki(obj: GameObject) -> Dictionary:
	var damaged_by: Array = []
	if int(obj.marks.get("damaged_by_turn", -1)) == state.turn_number:
		damaged_by = (obj.marks.get("damaged_by", {}) as Dictionary).keys()
	return {power = power_of(obj), toughness = toughness_of(obj), counters = obj.counters.duplicate(), damaged_by = damaged_by, creature = is_creature_now(obj),
		## (its types, colors, keywords and abilities: a land that was a creature, a creature that had lost its abilities)
		now = layers.snapshot(state, obj), colors = obj.colors_now(), abilities = layers.abilities_for(state, obj)}


func resolve_top() -> void:
	finish_top_resolution()


func finish_top_resolution() -> void:
	if not (state.stack is MagicStack) or (state.stack as MagicStack).is_empty():
		return
	var done: bool = (state.stack as MagicStack).resolve_top(self)
	if not done:
		return
	if state.end_turn_requested:
		state.end_turn_requested = false
		process_zone_events()
		turn.end_the_turn()
		return
	process_zone_events()
	if asking():
		return
	var sba_pending: bool = sba != null and sba.check(self)
	process_zone_events()
	if sba_pending or asking():
		return
	priority.give(state, state.active_player_id)


## Looks at zone changes since the last check: permanents that entered the battlefield fire their
## "when ~ enters" triggers (CR 603.6a), and a permanent that left returns what it exiled "until it
## leaves the battlefield" (CR 610.3). Run after every action and every resolution.
## What has happened so far is seen before the state checks change anything (damage by a creature that is about to die; an Aura still on the
## creature that just died), so its triggers fire (CR 603.6, 704.3).
func tell_events() -> void:
	if state.log != null and state.log.seq() != _zone_seq:
		process_zone_events()


func process_zone_events() -> void:
	if state == null or state.log == null:
		return
	## (a permanent is still entering: nothing else happens before that choice is made)
	if asking() and state.stack is MagicStack and not (state.stack as MagicStack).is_empty() and bool((state.stack as MagicStack).top().ctx.get("as_enters", false)):
		return
	if triggers != null:
		triggers.check_state(self)
		_check_tap_changes()
	var guard := 0
	while guard < 20:
		guard += 1
		var events: Array = state.log.since(_zone_seq)
		if events.is_empty():
			return
		_zone_seq = state.log.seq()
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
				triggers.on_event(self, e)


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
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		var ons: Dictionary = layers.trigger_ons(o.definition as CardDefinition) if layers != null else {}
		if ons.has("TAPPED") or ons.has("UNTAPPED"):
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
		var rc := str((g.definition as CardDefinition).kw().get("recover", ""))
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
			state.zones.move(obj.object_id, int(obj.marks.get("return_zone", EngineEnums.ZoneId.BATTLEFIELD)), obj.owner_id)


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
		or (obj.zone == EngineEnums.ZoneId.GRAVEYARD and not PlayEffects.allowed(self, action.player_id, obj).is_empty()))
	if not land_ok and not exile_land and not top_land:
		r.error = "land not in hand"
		return r
	if not _is_land(obj):
		r.error = "not a land"
		return r
	if Bans.forbids_land(self, action.player_id, obj):
		r.error = "you can't play lands"
		return r
	PlayEffects.used(PlayEffects.allowed(self, action.player_id, obj))
	var played_from := obj.zone
	## (a land another player owns, exiled with "you may play it", is played under your control)
	var moved: GameObject = state.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, action.player_id)
	if moved == null:
		r.error = "move failed"
		return r
	note_land_played(action.player_id)
	## "Whenever you play a land" (CR 305.1): playing it, not putting it onto the battlefield.
	if triggers != null:
		triggers.fire_any_player_event(self, "LAND_PLAYED", action.player_id, {object_id = moved.object_id, played_from = played_from})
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
	if obj == null or not obj.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.HAND] or obj.controller_id != action.player_id:
		r.error = "illegal source"
		return r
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
	if ab == null or not ab.is_mana() or (obj.zone == EngineEnums.ZoneId.HAND) != ab.restrictions.has("FROM_HAND"):
		r.error = "not a mana ability"
		return r
	if activation_locked(obj, true, ab):
		r.error = "can't be activated"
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
		if filter_pool == null or not filter_pool.can_pay(filter_cost):
			r.error = "needs %s from another source first" % ab_cost_text(ab)
			return r
		filter_pool.pay(filter_cost)
	## "Sacrifice a creature: Add {C}{C}." (Ashnod's Altar): the player's pick, if the action carries one.
	var mana_picks: Variant = action.extra.get("cost_picks", {})
	costs.picks = mana_picks if mana_picks is Dictionary else {}
	costs.named = int(action.extra.get("x", -1))
	if not costs.can_pay(obj, ab):
		costs.named = -1
		costs.picks = {}
		r.error = "cannot pay"
		return r
	costs.pay(obj, ab)
	## (what was paid, for "Add X mana ..." and "... for each storage counter removed this way")
	var mana_entry := StackEntry.new()
	mana_entry.source_id = obj.object_id
	mana_entry.controller_id = action.player_id
	mana_entry.ctx = {"x": maxi(0, costs.named), "amount": int(costs.paid.get("n", 0)), "cost": costs.paid}
	costs.picks = {}
	costs.named = -1
	if _cast_source != 0 and (_payment != null or _act_paying):
		_paid_by.append(obj.object_id)
	var sacrificed := ab.has_sacrifice_cost()
	## (CR 106.12: "tapping a permanent for mana" is using a mana ability of it with {T} in its cost)
	var tap_rules := TapMana.rules_for(self, obj, action.player_id) if ab.has_tap_cost() else []
	var tap_types := {}
	for fx in ab.effects:
		if fx is AbilityEffect and not mana_effect_happens(obj, fx):
			continue
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA":
			var amounts := _mana_amounts(obj, fx as AbilityEffect, mana_entry)
			var mana_text: String = amounts[0]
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
			## "Spend this mana only to cast creature spells" (CR 106.6): besides being usable only while paying for such a spell, the
			## mana stays marked in the pool, so what is left over can't pay for anything else.
			var spend_spec := _spend_only_of(ab)
			var mpool: ManaPool = mana.pool(action.player_id)
			if not spend_spec.is_empty() and mpool != null:
				mpool.spend_ok = pool_spend_ok
				for _rx in same_n:
					mpool.add_restricted(produced, spend_spec, obj.object_id)
			else:
				for _sx in same_n:
					mana.add(action.player_id, produced)
			## "Whenever you tap a land for mana, add one mana of any type that land produced" (Mirari's Wake-style doublers).
			if obj.definition is CardDefinition and (obj.definition as CardDefinition).is_land() and _has_land_mana_doubler(action.player_id):
				for sym in ["W", "U", "B", "R", "G", "C"]:
					var have := produced.colorless if sym == "C" else int(produced.get(sym.to_lower()))
					if have > 0:
						mana.add(action.player_id, ManaCost.parse("{%s}" % sym))
						break
			## Forsaken Monument: "Whenever you tap a permanent for {C}, add an additional {C}."
			if produced.colorless > 0:
				for _x in _extra_colorless_for(action.player_id):
					mana.add(action.player_id, ManaCost.parse("{C}"))
		elif fx is AbilityEffect and (fx as AbilityEffect).kind == &"DEAL_DAMAGE":
			## Pain lands: "~ deals 1 damage to you" happens as the mana is made.
			var hurt := int((fx as AbilityEffect).params.get("n", 0))
			RuleWords.hurt(self, action.player_id, hurt)
			state.log.append(EngineEnums.EventType.DAMAGE, action.player_id, {to_player = action.player_id, amount = hurt, object_id = obj.object_id})
			if sba != null:
				sba.check(self)
		elif fx is AbilityEffect and (fx as AbilityEffect).kind == &"FREEZE" and bool((fx as AbilityEffect).params.get("self", false)):
			## "~ doesn't untap during your next untap step." (Mogg Hollows): spent by that untap step (TurnManager._untap).
			obj.marks["frozen"] = true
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
		triggers.on_tap_for_mana(self, obj, action.player_id)
	if sacrificed:
		state.zones.sacrifice(obj.object_id)
	CostManager.AbilityCosts.leave(self, obj, ab, null)
	r.ok = true
	return r


func _submit_cast_spell(action: GameAction) -> SubmitResult:
	var obj: GameObject = state.objects.get(action.object_id)
	var theirs := obj != null and obj.controller_id != action.player_id and (can_play_from_exile(action.player_id, obj) or not PlayEffects.allowed(self, action.player_id, obj).is_empty())
	if theirs:
		obj.controller_id = action.player_id
	var r := _begin_cast(action)
	if theirs and not r.ok:
		_give_back(obj)
	return r


## A card in exile belongs to its owner again (casting it was called off).
func _give_back(obj: GameObject) -> void:
	if obj != null and obj.zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.GRAVEYARD]:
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
	if _cast_forbidden(obj):
		r.error = "can't cast it now"
		return r
	var cast_mode := str(action.extra.get("mode", ""))
	var from_exile := obj.zone == EngineEnums.ZoneId.EXILE and (can_play_from_exile(action.player_id, obj) or (cast_mode in KeywordRules.EXILE_MODES and obj.owner_id == action.player_id))
	var from_graveyard := obj.zone == EngineEnums.ZoneId.GRAVEYARD and (cast_mode in KeywordRules.GRAVEYARD_MODES \
		or (cast_mode == "" and not PlayEffects.allowed(self, action.player_id, obj).is_empty()))
	var from_top := can_play_from_top(action.player_id, obj)
	if obj.zone != EngineEnums.ZoneId.HAND and obj.zone != EngineEnums.ZoneId.COMMAND and not from_exile and not from_graveyard and not from_top:
		r.error = "not in hand or command"
		return r
	if from_exile and obj.controller_id != action.player_id and not can_play_from_exile(action.player_id, obj):
		r.error = "illegal spell"
		return r
	if _is_land(obj):
		r.error = "use PLAY_LAND"
		return r
	if not kw.timing_ok(action.player_id, obj, cast_mode):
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
	var sp: Ability = def.spell_ability() if def != null else null
	if sp != null and not sp.targets.is_empty() and str(_cast_plan.get("mode", cast_mode)) != "overload":
		_cast_queries = TargetingManager.TargetGroups.open(sp.targets, func(n: Variant) -> int: return amount_now(obj, n), int(_cast_plan.get("kicks", 0)))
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
	kw.pay_extras(player_id, _cast_plan, _cast_cover)
	var moved: GameObject = state.zones.move(obj.object_id, EngineEnums.ZoneId.STACK, player_id)
	if moved == null:
		r.error = "stack move failed"
		return r
	## ("until ~ is cast from exile", Lasting)
	if obj.zone == EngineEnums.ZoneId.EXILE:
		state.cast_from_exile[source_id] = true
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
		triggers.check_crime(self, player_id, entry.targets)
		triggers.on_expend(self, player_id, moved.mana_spent)
	kw.check_ward(entry)
	(state.stack as MagicStack).place_at(entry, _cast_base)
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
	## A creature sacrificed as an additional cost (Fling, Bone Splinters): its power and toughness as it was sacrificed.
	if plan.has("sacrificed_power"):
		entry.ctx["sacrificed"] = (plan.get("sac_ids", []) as Array).size()
		entry.ctx["sacrificed_power"] = int(plan["sacrificed_power"])
		entry.ctx["sacrificed_toughness"] = int(plan.get("sacrificed_toughness", 0))
		entry.ctx["sacrificed_mv"] = int(plan.get("sacrificed_mv", 0))
	var pool: ManaPool = mana.pool(entry.controller_id)
	if pool != null:
		spell.mana_spent = pool.spent_total
		spell.colors_spent = pool.spent_colors.keys()
		## Adamant: "If at least three blue mana was spent to cast this spell" (LayerManager.condition_met "spent_min")
		spell.marks["spent_amounts"] = pool.spent_amounts.duplicate()
	var def: CardDefinition = spell.definition as CardDefinition if spell.definition is CardDefinition else null
	## Fuse (CR 702.102): the other half's effects follow this half's.
	if spell.cast_mode == "fuse" and def != null and def.other_half != null:
		var osp: Ability = def.other_half.spell_ability()
		if osp != null:
			entry.effects.append_array(_untargeted(osp.effects, entry))
	## Splice onto Arcane (CR 702.47b): the spliced cards' effects are added after the spell's own.
	for sid in spell.marks.get("splice", []):
		var sc: GameObject = state.objects.get(int(sid))
		var sd: CardDefinition = sc.definition as CardDefinition if sc != null and sc.definition is CardDefinition else null
		var ssp: Ability = sd.spell_ability() if sd != null else null
		if ssp != null:
			entry.effects.append_array(_untargeted(ssp.effects, entry))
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
		PreconEffects.copy_spell(self, entry, entry.controller_id)


func def0_spell(spell: GameObject) -> Ability:
	var d: CardDefinition = spell.definition as CardDefinition if spell != null and spell.definition is CardDefinition else null
	return d.spell_ability() if d != null else null


## Effects of a spliced/fused half that need no targets of their own (a targeted one is skipped: one target list).
func _untargeted(effects: Array, entry: StackEntry) -> Array:
	var out: Array = []
	for e in effects:
		var fx := e as AbilityEffect
		if fx == null:
			continue
		if JSON.stringify(fx.params).contains("TARGET") and entry.targets.is_empty():
			continue
		out.append(fx)
	return out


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


## True while paying for (or asking if you can afford) a spell that may only be paid with mana produced by creatures.
func _creature_mana_only_ctx() -> bool:
	var target := _pay_ctx_object()
	if target == null or _pay_ctx_is_ability() or not (target.definition is CardDefinition):
		return false
	return (target.definition as CardDefinition).oracle_text.to_lower().contains("spend only mana produced by creatures to cast")


## Conditions printed on a mana ability: "Activate only if you control five or more lands" ({min_lands}) and
## "Spend this mana only to cast ..." ({spend_only}). Strings in `restrictions` are timing rules, checked elsewhere.
func _mana_restriction_ok(obj: GameObject, ab: Ability) -> bool:
	## "Spend only mana produced by creatures to cast this spell" (Myr Superion): only creatures may pay for it.
	if _creature_mana_only_ctx() and not (obj.definition is CardDefinition and _is_creature_now(obj)):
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
		if d.has("spend_only") and not _spend_spec_ok(d.spend_only as Dictionary, obj):
			return false
	return true


## Whether mana under a "Spend this mana only to ..." restriction (CR 106.6) may pay for the spell or ability being paid for (or
## asked about) now. `src` is the mana's source, for specs that refer to it ("of the chosen type").
func _spend_spec_ok(spec: Dictionary, src: GameObject) -> bool:
	## (mana that pays for anything, but does something for the spell it's spent on: Boseiju, Who Shelters All)
	if bool(spec.get("any_use", false)):
		return true
	var target := _pay_ctx_object()
	if target == null:
		return false
	if _pay_ctx_is_ability() and not bool(spec.get("abilities", false)):
		return false
	## ("Spend this mana only to activate abilities": no spells at all)
	if not _pay_ctx_is_ability() and bool(spec.get("no_spells", false)):
		return false
	## (an ability's source can have its own condition: "... or activate an ability" = any source)
	var q: Dictionary = spec.get("ability_query", spec.get("query", {})) if _pay_ctx_is_ability() else spec.get("query", {})
	return Query._matches(target, src if src != null else target, q)


## A mana ability's "Spend this mana only to ..." spec ({} when it has none).
func _spend_only_of(ab: Ability) -> Dictionary:
	for r in ab.restrictions:
		if r is Dictionary and (r as Dictionary).get("spend_only") is Dictionary:
			return (r as Dictionary).spend_only as Dictionary
	return {}


## ManaPool.spend_ok: restricted mana in a pool (added by a spell or a triggered / loyalty ability).
func pool_spend_ok(entry: Dictionary) -> bool:
	return _spend_spec_ok(entry.get("spec", {}) as Dictionary, state.objects.get(int(entry.get("src", 0))))


func _legal_mana_abilities(player_id: int) -> Array:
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
	## (and the cards in hand: "Exile ~ from your hand: Add {R}.")
	for oid in bf.object_ids + state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id).object_ids:
		var obj: GameObject = state.objects.get(oid)
		if obj == null or obj.controller_id != player_id:
			continue
		var held := obj.zone == EngineEnums.ZoneId.HAND
		if held and (_cast_source == obj.object_id or not (obj.definition is CardDefinition) or not (obj.definition as CardDefinition).oracle_text.contains("from your hand: Add")):
			continue
		if (own_tap_source != 0 and int(oid) == own_tap_source) or mana_locked.has(int(oid)):
			continue
		if obj.definition == null or not (obj.definition is CardDefinition):
			continue
		for a in _active_abilities(obj):
			var ab := a as Ability
			if ab == null or not ab.is_mana() or ab.restrictions.has("FROM_HAND") != held:
				continue
			if summoning_sickness_blocks(obj, ab):
				continue
			if not costs.can_pay(obj, ab):
				continue
			if not _mana_restriction_ok(obj, ab):
				continue
			if not _mana_text_makes_mana(obj, ab):
				continue
			var pool_cost := _pool_cost_of(ab, obj)
			if pool_cost != null:
				var lp: ManaPool = mana.pool(player_id)
				if lp == null or not lp.can_pay(pool_cost):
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


## "You may play an additional land on each of your turns." (CR 305.2a), read from the permanents' Oracle text.
func extra_land_drops(player_id: int) -> int:
	var n := 0
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return 0
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != player_id or not (o.definition is CardDefinition) or o.face_down or o.phased_out:
			continue
		var text := (o.definition as CardDefinition).oracle_text.to_lower()
		if text.contains("you may play an additional land on each of your turns") and not text.contains(", you may play an additional land on each"):
			n += 1
		## "As long as you control another Elf, you may play an additional land on each of your turns."
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.static_spec.has("extra_land") and layers != null \
					and layers.condition_met(state, o, ab.static_spec.get("condition", {})):
				n += int(ab.static_spec["extra_land"])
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
						and (layers == null or layers.condition_met(state, src, ab.static_spec.get("condition", {}))):
					return true
	for g in state.flash_grants:
		if int(g.pid) == player_id and int(g.turn) == state.turn_number:
			if Query._matches(obj, null, {"type": "creature", "subtype": str(g.subtype)}):
				return true
	return false


func _consume_flash_grant(player_id: int, spell: GameObject) -> void:
	for i in state.flash_grants.size():
		var g: Dictionary = state.flash_grants[i]
		if int(g.pid) == player_id and int(g.turn) == state.turn_number and Query._matches(spell, null, {"type": "creature", "subtype": str(g.subtype)}):
			state.flash_grants.remove_at(i)
			return


func _timing_ok_to_cast(player_id: int, obj: GameObject) -> bool:
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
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
	elif spell_obj != null and not _cast_targets.is_empty() and (_has_target_discount(spell_obj) or _strive_cost(spell_obj) != "" or _battlefield_text_has("that target ")):
		_cast_plan = kw.plan(player_id, spell_obj, _cast_extra)
	var spent_pool: ManaPool = mana.pool(player_id)
	if spent_pool != null:
		spent_pool.reset_spent()
	mana_locked = (_cast_plan.get("tap_ids", []) as Array).duplicate()
	_payment = (_cast_plan.cost as ManaCost).duplicate_cost() if _cast_plan.has("cost") else ManaCost.for_card(def.mana_cost if def else "", int(def.cmc) if def else 0)
	## Hybrid and Phyrexian symbols become plain pips now (CR 107.4e, 107.4f); Phyrexian life is paid up front.
	var life_to_pay := 0
	if not _payment.hybrid.is_empty():
		var chosen := resolve_hybrid(player_id, _payment)
		_payment = chosen.cost
		life_to_pay = int(chosen.life)
	## Convoke and delve cover what the mana sources can't (CR 702.51, 702.66).
	_cast_cover = {}
	if spell_obj != null and not _can_afford_plain(player_id, _payment):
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
		if chosen.has(tid) or targeting == null or not targeting.is_legal(self, q, tid, _cast_source) or not TargetingManager.fits_with(self, q, chosen, tid):
			r.error = "illegal target"
			return r
		chosen.append(tid)
		## "Any number of target creatures": another slot of the same kind opens after each choice.
		if bool(q.get("any_number", false)):
			_cast_queries.insert(slot + 1, q)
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
		if not _cast_targets.has(tid) and TargetingManager.fits_with(self, q, _cast_targets, int(tid)):
			out.append(tid)
	return out

## Leaves empty the optional slots that nothing can fill (CR 115.6: "up to one target creature" with no creature around can still be
## cast). True when every slot is settled.
func _fill_empty_slots() -> bool:
	while _cast_targets.size() < _cast_queries.size():
		var q: Dictionary = _cast_queries[_cast_targets.size()] if _cast_queries[_cast_targets.size()] is Dictionary else {}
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
## calls it again and it carries on from the pass it was at.
func apply_combat_damage() -> bool:
	combat_damage_paused = false
	if not (state.combat is CombatState):
		return true
	if state.players.is_empty():
		return true
	var cs := state.combat as CombatState
	if cs.damage_passes_done == 0:
		cs.damage_split = _combat_has_first_strike(cs)
	var split := cs.damage_split
	if split and cs.damage_passes_done < 1:
		if not _combat_damage_prepare(cs, true, true):
			combat_damage_paused = true
			return false
		_combat_damage_pass(cs, true, true)
		cs.damage_passes_done = 1
		if sba != null:
			sba.check(self)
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
	var band := _banding_group(cs)
	for aid in cs.attacker_ids:
		if band.has(int(aid)):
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
		if _assigns_as_unblocked(attacker) and not _blocker_ids(cs, int(aid)).is_empty() and defender >= 0 \
				and interactive_seats.has(attacker.controller_id) and not cs.damage_plans.has(ukey):
			var udec := PlayerDecision.new()
			udec.decision_id = state.next_stack_id
			udec.kind = &"OPTIONAL_YES_NO"
			udec.player_id = attacker.controller_id
			udec.link = "combat_unblocked:" + ukey
			udec.prompt = "Have %s assign its %d combat damage to %s as though it weren't blocked?" % [(attacker.definition as CardDefinition).name, power, state.players[defender].name]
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
		if not interactive_seats.has(attacker.controller_id):
			continue
		var key := _damage_key(int(aid), first_pass)
		if cs.damage_plans.has(key):
			continue
		_ask_combat_split(attacker, live, power, trample, defender, key)
		return false
	return true


## "You may have ~ assign its combat damage as though it weren't blocked." (Thorn Elemental, Lone Wolf, Rhinos)
func _assigns_as_unblocked(attacker: GameObject) -> bool:
	if _printed_line(attacker, "you may have ~ assign its combat damage as though it weren't blocked"):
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


func _ask_combat_split(attacker: GameObject, live: Array, power: int, trample: bool, defender: int, key: String) -> void:
	var dec := PlayerDecision.new()
	dec.decision_id = state.next_stack_id
	dec.kind = &"DISTRIBUTE"
	dec.player_id = attacker.controller_id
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
		dec.info[str(pid_key)] = {"label": str(state.players[defender].name), "detail": "trample: only after every blocker has lethal", "lethal": 0, "player": true}
	var auto := _default_assignment(attacker, live, power, trample, defender)
	var auto_str := {}
	for k in auto.keys():
		auto_str[str(k)] = auto[k]
	dec.info["default"] = auto_str
	state.pending_decision = dec
	state.mode = EngineEnums.EngineMode.AWAITING_DECISION
	state.awaiting = {player_id = attacker.controller_id, type = &"decision", decision_id = dec.decision_id}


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
	return has_keyword(obj, "Double strike") or not has_keyword(obj, "First strike")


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
	## Banding (CR 702.22): attacking creatures with banding fight as one band; blocking one blocks them all.
	var band := _banding_group(cs)
	var band_blockers: Array = []
	for baid in band:
		for bbid in _blocker_ids(cs, int(baid)):
			if not band_blockers.has(int(bbid)):
				band_blockers.append(int(bbid))
	var band_blocked := not band_blockers.is_empty()
	for aid in cs.attacker_ids:
		if band_blocked and band.has(int(aid)):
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
		if declared.is_empty():
			if defender >= 0:
				_combat_damage_to_player(attacker, defender, power)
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
				_combat_damage_to_player(attacker, defender, power)
				continue
		var trample := has_keyword(attacker, "Trample")
		## The attacking player's own split if they made one, else the automatic one. A blocked creature with no blockers left
		## deals no damage unless it has trample (CR 509.1h).
		var plan: Variant = cs.damage_plans.get(_damage_key(int(aid), first_pass))
		var assignment: Dictionary = plan if plan is Dictionary else _default_assignment(attacker, live, power, trample, defender)
		for b2 in live:
			var share := int(assignment.get((b2 as GameObject).object_id, 0))
			if share > 0:
				_combat_damage_to_object(attacker, b2 as GameObject, share)
		var to_player := int(assignment.get(TargetingManager.encode_player(defender), 0)) if defender >= 0 else 0
		if trample and to_player > 0:
			_combat_damage_to_player(attacker, defender, to_player)
	if band_blocked:
		_band_damage(cs, band, band_blockers, first_pass, split)


func _banding_group(cs: CombatState) -> Array:
	var group: Array = []
	for aid in cs.attacker_ids:
		var a: GameObject = state.objects.get(int(aid))
		if a != null and a.zone == EngineEnums.ZoneId.BATTLEFIELD and has_keyword(a, "Banding"):
			group.append(int(aid))
	return group if group.size() >= 2 else []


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
	var blocker_banding := false
	for b2 in blockers:
		if has_keyword(b2, "Banding"):
			blocker_banding = true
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
	return maxi(0, _toughness_of(target) - target.damage_marked)


## Damage from a spell or ability, or a fight (CR 120.3). Deathtouch and lifelink still count. Returns the damage dealt.
func damage_object(source: GameObject, target: GameObject, amount: int) -> int:
	var dealt := _damage_object(source, target, amount)
	Shields.flush(self)
	return dealt


func _damage_object(source: GameObject, target: GameObject, amount: int) -> int:
	if amount <= 0 or target == null or target.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return 0
	## CR 702.16e: damage from a source with a color the target has protection from is prevented.
	if protected_from(target, source):
		return 0
	## (prevented damage isn't dealt: no deathtouch, lifelink or "dealt damage" for it, CR 615.1)
	var room := damage_room(source, target)
	amount = _mark_damage(source, target, amount)
	if amount <= 0:
		return 0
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
		excess = _note_excess(target, amount - room),
	})
	if source != null:
		_apply_lifelink(source, amount)
	return amount


## How much damage from `source` a permanent takes before the rest is excess damage (CR 120.10).
func damage_room(source: GameObject, target: GameObject) -> int:
	if _is_creature_now(target):
		return _lethal_for(source, target) if source != null else maxi(0, _toughness_of(target) - target.damage_marked)
	if is_planeswalker_now(target):
		return int(target.counters.get("loyalty", 0))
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
	target.marks["damaged_by"] = by
	target.marks["damaged_by_turn"] = state.turn_number


## Damage to a creature: marked damage, or -1/-1 counters when the source has infect (CR 702.90b) or wither (CR 702.80a).
## Returns the damage actually dealt, after prevention.
func _mark_damage(source: GameObject, target: GameObject, amount: int, combat: bool = false) -> int:
	amount = apply_prevention(target, -1, amount, source.object_id if source != null else 0, combat)
	amount = _shield_counter_stops(target, amount, source.object_id if source != null else 0, combat)
	if amount <= 0:
		return 0
	## CR 120.3c: damage to a planeswalker removes that many loyalty counters from it.
	if is_planeswalker_now(target) and not _is_creature_now(target):
		target.counters["loyalty"] = maxi(0, int(target.counters.get("loyalty", 0)) - amount)
		return amount
	if source != null and (has_keyword(source, "Infect") or has_keyword(source, "Wither")):
		add_counters(target, "-1/-1", amount, source.controller_id)
	else:
		target.damage_marked += amount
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


func apply_prevention(target_obj: GameObject, target_player: int, amount: int, source_id: int = 0, combat: bool = false) -> int:
	var still := _left_after_prevention(target_obj, target_player, amount, source_id, combat)
	still = Shields.left(self, target_obj, target_player, still, source_id, combat)
	return DamageMods.changed(self, target_obj, target_player, still, source_id, combat)


## Shield counters (CR 122.1c): "If damage would be dealt to this permanent, prevent that damage and remove a shield counter from it." All the
## combat damage dealt at the same time takes one counter. Damage that can't be prevented is dealt, and the counter still goes (CR 615.12).
func _shield_counter_stops(target: GameObject, amount: int, source_id: int, combat: bool) -> int:
	if amount <= 0:
		return amount
	if int(target.marks.get("shield_used_in", -1)) == state.damage_event:
		return amount if _unpreventable(source_id, combat) else 0
	if not _spend_shield_counter(target):
		return amount
	target.marks["shield_used_in"] = state.damage_event
	return amount if _unpreventable(source_id, combat) else 0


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
func _unpreventable(source_id: int, combat: bool = false) -> bool:
	## "The damage can't be prevented." (Combust): said by the effect that deals it.
	if sure_damage:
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
	if amount > 0 and _unpreventable(source_id, in_combat):
		return amount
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
	## Umbra armor: an Aura with it on this permanent is destroyed instead and the damage is removed.
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	for oid in bf.object_ids:
		var a: GameObject = state.objects.get(oid)
		if a != null and a.attached_to == obj.object_id and a.definition is CardDefinition and not layers.loses_abilities(state, a):
			var akw := (a.definition as CardDefinition).kw()
			if akw.has("umbra_armor") or akw.has("totem_armor"):
				obj.damage_marked = 0
				obj.deathtouch_damage = false
				state.zones.move(a.object_id, EngineEnums.ZoneId.GRAVEYARD, a.owner_id)
				return false
	## "It can't be regenerated." (CR 701.19c): set for this turn by the spell or ability that destroys or damages it.
	if obj.regen_shields > 0 and int(obj.marks.get("no_regen_turn", -1)) != state.turn_number:
		obj.regen_shields -= 1
		obj.tapped = true
		obj.damage_marked = 0
		obj.deathtouch_damage = false
		if state.combat is CombatState:
			var cs := state.combat as CombatState
			cs.attacker_ids.erase(obj.object_id)
			for k in cs.blockers.keys():
				(cs.blockers[k] as Array).erase(obj.object_id)
		return false
	return state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id) != null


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
	var out: Array = []
	if obj == null or not (obj.definition is CardDefinition) or obj.face_down:
		return out
	var lose := layers != null and layers.loses_abilities(state, obj)
	if not lose:
		for raw in (obj.definition as CardDefinition).oracle_text.split("\n"):
			var low := str(raw).to_lower().strip_edges()
			var i := low.find("protection from ")
			if i < 0 or (i > 0 and not low.substr(0, i).strip_edges().ends_with(",")):
				continue
			out.append_array(KeywordDb.qualities(low.substr(i).split("(")[0].split(";")[0].strip_edges()))
	if layers != null:
		for kw in layers.snapshot(state, obj).get("keywords", PackedStringArray()):
			if str(kw).to_lower().begins_with("protection from "):
				out.append_array(KeywordDb.qualities(str(kw)))
	return out


## Whether a source has one of these qualities (KeywordDb.qualities): "protection from black", "hexproof from artifacts and enchantments".
func has_quality(source: GameObject, list: Array) -> bool:
	if list.is_empty() or source == null or not (source.definition is CardDefinition):
		return false
	var colors := source.colors_now()
	for q in list:
		if q.has("everything") or (q.has("color") and colors.has(str(q.color))) or (q.has("mono") and colors.size() == 1) or (q.has("multi") and colors.size() > 1):
			return true
		if (q.has("mv_min") and (source.definition as CardDefinition).cmc >= int(q.mv_min)) or (q.has("mv_max") and (source.definition as CardDefinition).cmc <= int(q.mv_max)):
			return true
		if q.has("query") and Query._matches(source, source, q.query):
			return true
	return false


## Whether an Aura or Equipment may be on `host` (CR 704.5m, 704.5n): what its enchant ability names (or a creature, for Equipment), and
## nothing the host has protection from. "This effect doesn't remove this Aura" keeps the ones that say so.
func attachment_ok(att: GameObject, host: GameObject) -> bool:
	var def := att.definition as CardDefinition
	if def == null or host.phased_out:
		return true
	var line := layers.line_now(state, att) if layers != null and att.zone == EngineEnums.ZoneId.BATTLEFIELD else def.type_line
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
	return has_quality(source, protections(obj))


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
		if not bool(w.next) and int(w.pid) == spell.controller_id and int(w.turn) == state.turn_number and Query._matches(spell, spell, w.filter):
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
				"legendary", "snow":
					ok = ok and line.contains(str(w).capitalize())
				_:
					ok = ok and Query._matches(o, o, {"subtype": str(w).capitalize()})
		if ok:
			return true
	return false


func _combat_damage_to_object(source: GameObject, target: GameObject, amount: int) -> void:
	if protected_from(target, source):
		return
	var room := damage_room(source, target)
	amount = _mark_damage(source, target, amount, true)
	if amount <= 0:
		return
	_note_damaged_by(source, target)
	if has_keyword(source, "Deathtouch"):
		target.deathtouch_damage = true
	state.log.append(EngineEnums.EventType.DAMAGE, source.controller_id, {
		to_object = target.object_id,
		amount = amount,
		object_id = source.object_id,
		combat = true,
		to_def = target.definition,
		to_controller = target.controller_id,
		to_ref = target,
		excess = _note_excess(target, amount - room),
	})
	_apply_lifelink(source, amount)
	if triggers != null and amount > 0 and is_creature_now(target):
		triggers.on_combat_damage_to_creature(self, source, target, amount)


func _combat_damage_to_player(source: GameObject, player_id: int, amount: int) -> void:
	if player_id < 0 or player_id >= state.players.size():
		return
	amount = apply_prevention(null, player_id, amount, source.object_id if source != null else 0, true)
	## Infect (CR 702.90b): damage to a player is poison counters instead of life loss. Toxic N (CR 702.164)
	## adds N poison counters on top of normal damage.
	if has_keyword(source, "Infect"):
		state.players[player_id].poison += amount
	else:
		RuleWords.hurt(self, player_id, amount)
	if amount > 0:
		state.players[player_id].poison += keyword_n(source, "toxic")
		kw.note_player_damaged(player_id, source, true, amount)
	state.log.append(EngineEnums.EventType.DAMAGE, state.active_player_id, {
		to_player = player_id,
		amount = amount,
		object_id = source.object_id,
		combat = true,
	})
	if triggers != null:
		triggers.on_combat_damage_to_player(self, source, player_id, amount)
	## CR 903.10a: combat damage from a commander (infect included) is tallied per commander; 21 from one
	## commander loses the game (SbaManager._check_commander_damage).
	if source.is_commander and amount > 0:
		var key := str(source.owner_id) + ":" + str((source.definition as CardDefinition).name if source.definition is CardDefinition else source.object_id)
		var prev := int(state.players[player_id].commander_damage_from.get(key, 0))
		state.players[player_id].commander_damage_from[key] = prev + amount
	_apply_lifelink(source, amount)


## Lifelink (CR 702.15b): the source's controller gains that much life.
func _apply_lifelink(source: GameObject, amount: int) -> void:
	if amount <= 0 or not has_keyword(source, "Lifelink"):
		return
	gain_life(source.controller_id, amount, source.object_id)


## A player gains life (CR 119.3), with what stops, adds to or multiplies it ("If you would gain life, you gain twice that much life
## instead."). `object_id`: the source, for lifelink.
func gain_life(pid: int, amount: int, object_id: int = 0) -> void:
	if amount <= 0 or pid < 0 or pid >= state.players.size() or executor.life_gain_blocked(self, pid):
		return
	var gained := amount * executor.life_gain_mult(self, pid) + executor.life_gain_bonus(self, pid)
	state.players[pid].life += gained
	var ev := {to_player = pid, amount = gained, gain = true}
	if object_id != 0:
		ev["object_id"] = object_id
	state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, ev)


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
	## "Target creature attacks target opponent this turn if able.": that player, whoever was picked for it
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
		if not CombatRules.may_attack(self, state.objects.get(int(raw)), int(assigned.get(int(raw), requested_defender))):
			r.error = "%s can't attack that player" % (state.objects[int(raw)].definition as CardDefinition).name
			return r
	ids = _pay_attack_tax(action.player_id, ids, requested_defender, assigned, use_map, picked)
	if not (state.combat is CombatState):
		state.combat = CombatState.new()
	var cs := state.combat as CombatState
	cs.attacker_ids.clear()
	cs.blockers.clear()
	cs.defenders.clear()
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
			obj.marks["fought_turn"] = state.turn_number
			obj.marks["fought_in"] = (state.combat as CombatState).get_instance_id() if state.combat is CombatState else 0
			state.attacks_this_turn.append({"id": oid, "obj": obj, "controller": obj.controller_id, "defender": int(assigned[oid]) if use_map else requested_defender})
		if obj != null and not has_keyword(obj, "Vigilance"):
			if not obj.tapped:
				obj.marks["attack_tap"] = true
			obj.tapped = true
		if use_map:
			cs.defenders[oid] = int(assigned[oid])
		else:
			cs.defenders[oid] = requested_defender
	if use_map and not cs.attacker_ids.is_empty():
		cs.defending_player_id = int(cs.defenders[cs.attacker_ids[0]])
	else:
		cs.defending_player_id = requested_defender
	if not ids.is_empty():
		state.log.append(EngineEnums.EventType.ATTACK, action.player_id, {
			attackers = ids.duplicate(),
			to_player = cs.defending_player_id,
		})
	r.ok = true
	return r


func _submit_declare_blockers(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if state.step != EngineEnums.Step.DECLARE_BLOCKERS:
		r.error = "not declare blockers"
		return r
	if action.player_id != int(state.awaiting.get("player_id", -1)):
		r.error = "not your priority"
		return r
	if not (state.combat is CombatState):
		r.error = "no combat"
		return r
	var cs := state.combat as CombatState
	var raw: Variant = action.extra.get("blockers", {})
	if not (raw is Dictionary):
		r.error = "blockers must be a dictionary"
		return r
	var next_blocks: Dictionary = cs.blockers.duplicate()
	var block_bill := {}
	var used := {}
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
	for few_b in blocking_ids:
		if CombatRules.lonely(self, state.objects.get(int(few_b)), blocking_ids.keys(), "block"):
			r.error = "%s needs other blockers with it (read the card: right-click it)" % (state.objects[int(few_b)].definition as CardDefinition).name
			return r
	## "All creatures able to block ~ do so." (Lure, CR 509.1c): each creature that could block it must, unless it is blocking
	## another attacker with the same requirement (that obeys as many requirements as it can).
	for lure_id in cs.attacker_ids:
		var lure: GameObject = state.objects.get(int(lure_id))
		if lure == null or not lures_blockers(lure):
			continue
		for able_id in _creature_ids_of(action.player_id):
			## (nobody has to pay to block: CR 509.1c)
			if not _can_block(int(able_id), action.player_id, int(lure_id)) or not _block_toll(int(able_id), int(lure_id)).is_empty():
				continue
			var blocking_lure := false
			for lk in next_blocks.keys():
				if (next_blocks[lk] as Array).has(int(able_id)) and lures_blockers(state.objects.get(int(lk))):
					blocking_lure = true
			if not blocking_lure:
				r.error = "every creature able to block %s must block it" % (lure.definition as CardDefinition).name
				return r
	## "Target creature blocks ~ this turn if able." (CR 509.1c): if it can block that attacker (or any, for "blocks this turn if
	## able"), it must block one that its requirement names.
	for req_id in _creature_ids_of(action.player_id):
		var want := forced_block(state.objects.get(int(req_id)))
		if want < 0:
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
	## "~ must be blocked if able": some free creature of the defender has to block it.
	for must_id in cs.attacker_ids:
		var must_obj: GameObject = state.objects.get(int(must_id))
		if must_obj == null or not _enough_blockers(int(must_id), action.player_id):
			continue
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
	cs.blockers = next_blocks
	cs.blocks_declared = true
	var any_block := false
	for akey in next_blocks.keys():
		var group_v: Variant = next_blocks[akey]
		if group_v is Array:
			for bid in (group_v as Array):
				any_block = true
				state.log.append(EngineEnums.EventType.BLOCK, action.player_id, {
					blocker_id = int(bid), attacker_id = int(akey),
				})
	if not any_block:
		state.log.append(EngineEnums.EventType.BLOCK, action.player_id, {blocker_id = 0, attacker_id = 0})
	r.ok = true
	return r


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


## A blocking requirement on this creature this turn: the attacker it must block, 0 for "blocks this turn if able" or "blocks each
## combat if able" (any attacker), -1 for none.
func forced_block(blocker: GameObject) -> int:
	if blocker == null:
		return -1
	if int(blocker.marks.get("must_block_turn", -1)) == state.turn_number:
		return int(blocker.marks.get("must_block_id", 0))
	return 0 if CombatRules.must(self, blocker, "block") else -1


## "All creatures able to block ~ do so." (Lure-style, CR 509.1c), its own rule or one given to it, or an effect for this turn.
func lures_blockers(attacker: GameObject) -> bool:
	return attacker != null and (int(attacker.marks.get("lure turn", -1)) == state.turn_number or CombatRules.has(self, attacker, "lure"))


## "~ can't be blocked by more than one creature.", its own rule or one given to it (Challenger Troll, an Equipment).
func single_blocker_only(attacker: GameObject) -> bool:
	return attacker != null and CombatRules.has(self, attacker, "one_blocker")


func can_be_sacrificed(obj: GameObject) -> bool:
	return obj != null and not CombatRules.has(self, obj, "no_sacrifice")


## Paying life is losing it (CR 119.4): what watches for lost life sees it.
func pay_life(pid: int, n: int) -> void:
	if n > 0:
		state.players[pid].life -= n
		state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {to_player = pid, amount = n, gain = false})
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
	if obj.controller_id != defender_id or obj.tapped:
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
	## Protection (CR 702.16f): it can't be blocked by creatures of a color it has protection from.
	if protected_from(attacker, obj):
		return false
	## Flying (CR 702.9b): only creatures with flying or reach can block it.
	if has_keyword(attacker, "Flying") and not (has_keyword(obj, "Flying") or has_keyword(obj, "Reach")):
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
	for lw in landwalks_of(attacker):
		if _controls_land_kind(defender_id, str(lw)) and not despite.has("landwalk"):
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
	return _toughness_of(obj) if CombatRules.has(self, obj, "by_toughness") else _power_of(obj)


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
	var guard := 0
	while not _payment.is_zero() and guard < 24:
		guard += 1
		var pool: ManaPool = mana.pool(player_id)
		if pool != null and not _creature_mana_only_ctx() and pool.can_pay(_payment):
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
	if pool2 != null and _payment != null and not _creature_mana_only_ctx() and pool2.can_pay(_payment):
		pool2.pay(_payment)
		_payment = ManaCost.new()
		return true
	return _payment != null and _payment.is_zero()


func _pick_auto_mana(player_id: int) -> GameAction:
	var acts: Array = _legal_mana_abilities(player_id)
	## Colors still missing once what is already floating in the pool is counted.
	var pool: ManaPool = mana.pool(player_id)
	var need := {}
	for k in ["w", "u", "b", "r", "g", "colorless"]:
		need[k] = maxi(0, int(_payment.get(k)) - (pool.usable(k) if pool != null else 0))
	## Colored needs first, then generic; in each, sources that always make the same mana go first, so a
	## flexible source (any color, a dual land) is still free for whatever color is left over.
	for for_generic in [false, true]:
		if for_generic and _payment.generic <= 0:
			break
		## Mana that makes the spell uncounterable (Cavern of Souls) goes into the generic part before any other.
		if for_generic:
			for ra in acts:
				if _shields_spell(ra as GameAction):
					return ra
		for flexible in [false, true]:
			for a in acts:
				var ga := a as GameAction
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
	for c in ab.costs:
		if c is AbilityCost and (c as AbilityCost).kind in [&"SACRIFICE", &"RETURN_OWN", &"DISCARD", &"PART"]:
			return true
	return false


## How much mana one effect of a mana ability of `obj` makes now: [the mana, how many times that same mana]. `entry` knows what was paid.
func _mana_amounts(obj: GameObject, fx: AbilityEffect, entry: StackEntry) -> Array:
	var mana_text := str(fx.params.get("mana", ""))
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
			var mana_text: String = str(amounts[0]).repeat(int(amounts[1]))
			if mana_text.contains("{OPP}"):
				var opp := opponent_land_colors(obj.controller_id)
				mana_text = "{%s}" % "|".join(PackedStringArray(opp)) if not opp.is_empty() else ""
			if mana_text.contains("{OWN}"):
				var own_cols := own_land_colors(obj.controller_id)
				mana_text = "{%s}" % "|".join(PackedStringArray(own_cols)) if not own_cols.is_empty() else ""
			if mana_text.contains("|CHOSEN}"):
				mana_text = mana_text.replace("|CHOSEN}", ("|%s}" % obj.chosen_color) if obj.chosen_color != "" else "}")
			if mana_text.contains("{CHOSEN}"):
				mana_text = mana_text.replace("{CHOSEN}", "{%s}" % obj.chosen_color if obj.chosen_color != "" else "")
			var raw := ManaCost.parse(mana_text)
			if resolve:
				return resolve_mana(obj.controller_id, raw)
			## ("three mana of any one color": those three are the same)
			if int(amounts[1]) > 1 and not raw.choices.is_empty():
				raw.set_meta("one_color", true)
			return raw
	return null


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
	for opt in produced.choices:
		var allowed: Array = []
		for c in opt:
			if str(c) == "CI":
				allowed.append_array(identity)
			else:
				allowed.append(str(c))
		if allowed.is_empty():
			continue
		var pick := str(allowed[0])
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


func _land_colors(player_id: int, own: bool) -> Array:
	var found := {}
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var o: GameObject = state.objects.get(oid)
			if o == null or (o.controller_id == player_id) != own or not (o.definition is CardDefinition):
				continue
			if not layers.is_land(state, o):
				continue
			for a in layers.abilities_for(state, o):
				for fx in ((a as Ability).effects if (a as Ability).kind == &"MANA" else []):
					if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA":
						var t := str((fx as AbilityEffect).params.get("mana", ""))
						if t.contains("OPP") or t.contains("OWN"):
							continue
						if o.chosen_color != "":
							t = t.replace("{CHOSEN}", "{%s}" % o.chosen_color).replace("|CHOSEN}", "|%s}" % o.chosen_color)
						else:
							t = t.replace("{CHOSEN}", "").replace("|CHOSEN}", "}")
						var raw := ManaCost.parse(t)
						for pair in [["W", raw.w], ["U", raw.u], ["B", raw.b], ["R", raw.r], ["G", raw.g]]:
							if int(pair[1]) > 0:
								found[pair[0]] = true
						for opt in raw.choices:
							for c in opt:
								if str(c) == "CI":
									for ci in commander_identity(o.controller_id):
										found[str(ci)] = true
								elif str(c) in ["W", "U", "B", "R", "G"]:
									found[str(c)] = true
	var out: Array = []
	for c in ["W", "U", "B", "R", "G"]:
		if found.has(c):
			out.append(c)
	return out


## False for a mana ability that would make no mana right now (Exotic Orchard with no opposing lands).
func _mana_text_makes_mana(obj: GameObject, ab: Ability) -> bool:
	for fx in ab.effects:
		if fx is AbilityEffect and (fx as AbilityEffect).kind == &"ADD_MANA" and str((fx as AbilityEffect).params.get("mana", "")).contains("OPP"):
			return not opponent_land_colors(obj.controller_id).is_empty()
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
	var pool: ManaPool = mana.pool(player_id)
	## Floating mana can't be spent on a spell that wants creature mana (nothing remembers where it came from).
	if pool != null and not _creature_mana_only_ctx():
		## (restricted mana counts only for what it may pay for: ManaPool.usable)
		for key in ["w", "u", "b", "r", "g", "colorless"]:
			for _i in pool.usable(key):
				slots.append([key.to_upper() if key != "colorless" else "C"])
	var by_object := {}
	for a in _legal_mana_abilities(player_id):
		var ga := a as GameAction
		## (mana that costs a card or creature is the player's own decision: it counts once it's in the pool)
		if _consumes_cards(ga.object_id, ga.ability_id):
			continue
		var raw := _produced_mana(ga.object_id, ga.ability_id, false)
		if raw != null:
			if not by_object.has(ga.object_id):
				by_object[ga.object_id] = []
			(by_object[ga.object_id] as Array).append(raw)
	var identity := commander_identity(player_id)
	var tap_rules := TapMana.all_rules(self)
	for oid in by_object.keys():
		var list: Array = by_object[oid]
		if not tap_rules.is_empty():
			slots.append_array(TapMana.slots(self, tap_rules, player_id, state.objects.get(int(oid)), list, identity))
			continue
		if list.size() > 1:
			## One land with several abilities (a dual-type land) taps for just one of them.
			var union: Array = []
			for raw in list:
				for slot in _slots_of(raw, identity):
					for c in slot:
						if not union.has(c):
							union.append(c)
			slots.append(union)
		else:
			var from := slots.size()
			slots.append_array(_slots_of(list[0], identity))
			if (list[0] as ManaCost).has_meta("one_color"):
				_slot_ties.append(range(from, slots.size()))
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
				if fab == null or not fab.is_mana():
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
		parts.append("/".join(PackedStringArray(slot)))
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
			if str(o) != "2" and str(o) != "P":
				options.append(str(o))
		if (sym as Array).has("2"):
			options.append("2")
		if (sym as Array).has("P"):
			options.append("P")
		var next: Array = []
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
					"2": c.generic += 2
					"P": life += 2
				next.append({"cost": c, "life": life})
		variants = next
	return variants


## The cheapest affordable way to pay `cost`'s hybrid symbols; the first variant when none is affordable.
func resolve_hybrid(player_id: int, cost: ManaCost) -> Dictionary:
	var variants := hybrid_variants(cost)
	for v in variants:
		if _variant_ok(player_id, v):
			return v
	return variants[0]


func _variant_ok(player_id: int, v: Dictionary) -> bool:
	if int(v.life) > 0 and state.players[player_id].life < int(v.life):
		return false
	return _can_afford_plain(player_id, v.cost)


## True if the player's pool and untapped mana sources can pay `cost`, colors included.
func can_afford(player_id: int, cost: ManaCost) -> bool:
	if cost.hybrid.is_empty():
		return _can_afford_plain(player_id, cost)
	for v in hybrid_variants(cost):
		if _variant_ok(player_id, v):
			return true
	return false


func _can_afford_plain(player_id: int, cost: ManaCost) -> bool:
	var slots := mana_slots(player_id)
	var pips: Array = []
	for pair in [["W", cost.w], ["U", cost.u], ["B", cost.b], ["R", cost.r], ["G", cost.g], ["C", cost.colorless]]:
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
	var tie: Array = ties[0]
	for c in slots[int(tie[0])]:
		var fixed := slots.duplicate()
		for i in tie:
			fixed[int(i)] = [c]
		if _afford_with_ties(pips, fixed, ties.slice(1), generic):
			return true
	return false


func _assign_pips(pips: Array, i: int, slots: Array, used: Array, generic: int) -> bool:
	if i >= pips.size():
		var free := 0
		for u in used:
			if not u:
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
	var c := cost.duplicate_cost()
	if not c.hybrid.is_empty():
		var pick := resolve_hybrid(player_id, c)
		if int(pick.life) > 0 and state.players[player_id].life < int(pick.life):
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
func can_play_from_graveyard(pid: int, obj: GameObject) -> bool:
	if obj == null or obj.zone != EngineEnums.ZoneId.GRAVEYARD or obj.owner_id != pid or not (obj.definition is CardDefinition):
		return false
	var is_land_card := (obj.definition as CardDefinition).is_land()
	for perm in play_from_top_permissions(pid, "play_from_graveyard"):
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
	var is_land_card := (obj.definition as CardDefinition).is_land()
	for perm in play_from_top_permissions(pid):
		var spec: Dictionary = (perm as Dictionary)["spec"]
		if is_land_card:
			if bool(spec.get("lands", false)):
				return true
			continue
		for f in spec.get("spells", []):
			if (f as Dictionary).is_empty() or Query._matches(obj, (perm as Dictionary)["source"], f as Dictionary):
				return true
	return false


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
	n = (n + add) * mult
	state.players[player_id].energy += n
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
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	obj.discarded_turn = state.turn_number
	note_fact(player_id, "discarded")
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
		if triggers != null:
			triggers.on_discarded(self, gone, obj.owner_id)
	return gone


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
		if obj != null and obj.zone == EngineEnums.ZoneId.STACK:
			state.zones.move(obj.object_id, EngineEnums.ZoneId.GRAVEYARD, obj.owner_id)
	return true


## The largest X an ability with `per` {X} symbols and the fixed cost `base` can be activated with right now.
func max_x_for(player_id: int, base: ManaCost, per: int = 1) -> int:
	var n := 0
	for i in range(0, 40):
		var c := base.duplicate_cost()
		c.generic += i * per
		if not _can_afford_plain(player_id, c):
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
	return range(most, low - 1, -1)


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
	var n := max_x_for(player_id, base, per)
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
		if obj.summoned_this_turn and not _has_haste(obj):
			continue
		## "~ can attack this turn as though it didn't have defender." (Skyclave Squid): a mark for this turn (CR 702.3b).
		if has_keyword(obj, "Defender") and int(obj.marks.get("ignore_defender_turn", -1)) != state.turn_number and not _defender_ignored(obj):
			continue
		## "~ can't attack.", "Target creature can't attack this turn." (Martyred Rusalka), "Enchanted creature can't attack you"
		if not CombatRules.may_attack_someone(self, obj):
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


## "~ can't attack unless defending player controls an Island." (CR 508.1c): some opponent must control a permanent of that type.
func _attack_allowed_vs_defenders(obj: GameObject) -> bool:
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
	if not def.oracle_text.contains("unless defending player controls"):
		return true
	var m := RegEx.create_from_string("(?i)can't attack unless defending player controls an? ([a-z]+)").search(def.oracle_text)
	if m == null:
		return true
	var need := m.get_string(1).substr(0, 1).to_upper() + m.get_string(1).substr(1).to_lower()
	for p in state.players:
		if p.player_id == obj.controller_id or p.lost:
			continue
		if Query.count_objects(state, obj, {"controller_id": p.player_id, "subtype": need}) > 0:
			return true
	return false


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
			if str(ban.get("counter", "")) == counter and Query._matches(obj, bsrc, ban.get("query", {}) as Dictionary):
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
func counters_to_put(obj: GameObject, counter_name: String, n: int) -> int:
	if obj == null or n <= 0:
		return n
	var plus := 0
	var factor := 1
	for pair in _replacement_statics("counter_repl", ["counter"]):
		var src: GameObject = pair[0]
		var spec: Dictionary = pair[1]
		if bool(spec.get("yours", true)) and src.controller_id != obj.controller_id:
			continue
		var only := str(spec.get("counter", ""))
		if only != "" and only != counter_name:
			continue
		if str(spec.get("on", "permanent")) == "creature" and not is_creature_now(obj):
			continue
		plus += int(spec.get("plus", 0))
		factor *= int(spec.get("factor", 1))
	return (n + plus) * factor


## Puts `n` counters named `counter_name` on `obj`, through the replacement statics above (and "can't have counters put on
## it"). Returns how many were put. `by`: the player who puts them there, when it's no spell's or ability's doing.
func add_counters(obj: GameObject, counter_name: String, n: int, by: int = -1) -> int:
	if obj == null or n <= 0 or counters_prevented(obj, counter_name):
		return 0
	var k := counters_to_put(obj, counter_name, n) if obj.zone == EngineEnums.ZoneId.BATTLEFIELD else n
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
	## "Enchanted creature ... its activated abilities can't be activated" (Arrest): an Aura on it.
	if layers != null:
		for spec in layers.attached_specs(state, obj, "no_activate"):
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
			if Query._matches(obj, bsrc, bab.static_spec["cant_activate"] as Dictionary):
				return true
	return false


## "You can't cast ~ unless an opponent lost life this turn" (Rakdos, Lord of Riots).
func _cast_forbidden(obj: GameObject) -> bool:
	if not (obj.definition is CardDefinition):
		return false
	## "Each player can't cast more than one spell each turn." (Rule of Law, Eidolon of Rhetoric): one already cast this turn.
	if obj.controller_id >= 0 and obj.controller_id < state.players.size() and state.players[obj.controller_id].spells_this_turn.size() >= 1 \
			and _battlefield_text_has("can't cast more than one spell each turn"):
		return true
	if Bans.forbids_cast(self, obj.controller_id, obj):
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
	var in_gy := obj != null and obj.zone in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.HAND] and obj.owner_id == action.player_id
	var ab: Ability = _ability_on(obj, action.ability_id)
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
	for oid in sources:
		var obj: GameObject = state.objects.get(oid)
		if obj == null:
			continue
		var mine := obj.controller_id == player_id
		## (another player's permanent: only "Any player may activate this ability", CR 602.2)
		if not mine and not (obj.definition is CardDefinition and (obj.definition as CardDefinition).oracle_text.contains("Any player may activate")):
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
	return true


func _has_haste(obj: GameObject) -> bool:
	return has_keyword(obj, "Haste")


## Current keywords (after continuous effects) when layers exist, printed keywords otherwise.
func has_keyword(obj: GameObject, keyword: String) -> bool:
	if obj == null:
		return false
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
		return layers.abilities_for(state, obj)
	if not (obj.definition is CardDefinition):
		return []
	var out: Array = []
	for a in (obj.definition as CardDefinition).abilities:
		if a is Ability and not (a as Ability).granted:
			out.append(a)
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
	if ab.restrictions.has("FROM_GRAVEYARD"):
		if obj.zone != EngineEnums.ZoneId.GRAVEYARD:
			return "NOT_IN_GRAVEYARD"
	## Its own card is discarded, exiled or shown from the hand: it works only there (channel CR 702.34, forecast CR 702.57).
	elif ab.restrictions.has("FROM_HAND"):
		if obj.zone != EngineEnums.ZoneId.HAND:
			return "FROM_HAND"
	elif obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return "NOT_BATTLEFIELD"
	var actor := int(state.awaiting.get("player_id", -1))
	if state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
		return "NOT_YOUR_PRIORITY"
	if actor != obj.controller_id and not ab.restrictions.has("ANY_PLAYER"):
		return "NOT_CONTROLLER"
	## "~ loses this ability and becomes an Aura enchantment"
	if obj.marks.has("as_aura") and ab.effects.any(func(fx) -> bool: return str((fx as AbilityEffect).kind) == "BECOME_AURA"):
		return "NO_ABILITY"
	if ab.restrictions.has("SORCERY_SPEED"):
		if actor != state.active_player_id or not _is_main_phase() or not _stack_empty():
			return "NOT_SORCERY_SPEED"
	## CR 606.3: one loyalty ability of a permanent per turn, at sorcery speed.
	if ab.restrictions.has("LOYALTY"):
		if actor != state.active_player_id or not _is_main_phase() or not _stack_empty():
			return "NOT_SORCERY_SPEED"
		if obj.loyalty_turn == state.turn_number:
			return "LOYALTY_USED"

	## Boast (CR 702.142a): only if it attacked this turn, and only once each turn.
	if ab.restrictions.has("BOAST") and (obj.attacked_turn != state.turn_number or int(obj.marks.get("boast_turn", -1)) == state.turn_number):
		return "NOT_BOASTABLE"
	## Forecast (CR 702.57): only during your upkeep and only once each turn.
	if ab.restrictions.has("FORECAST") and (actor != state.active_player_id or state.step != EngineEnums.Step.UPKEEP or int(obj.marks.get("forecast_turn", -1)) == state.turn_number):
		return "NOT_FORECAST_TIME"
	## Exhaust (CR 702.177a): each exhaust ability once.
	if ab.restrictions.has("EXHAUST") and bool(obj.marks.get("exhausted_" + str(ab.ability_id), false)):
		return "EXHAUSTED"
	## Power-up (CR 702.193a): each power-up ability once.
	if ab.restrictions.has("POWER_UP") and bool(obj.marks.get("exhausted_" + str(ab.ability_id), false)):
		return "POWERED_UP"
	## Max speed (CR 702.178): only while its controller's speed is 4.
	if ab.restrictions.has("MAX_SPEED") and state.players[obj.controller_id].speed < 4:
		return "NOT_MAX_SPEED"
	if ab.restrictions.has("MY_TURN") and actor != state.active_player_id:
		return "NOT_YOUR_TURN"
	if ab.restrictions.has("ONCE_EACH_TURN") and int(obj.marks.get("act_turn_" + str(ab.ability_id), -1)) == state.turn_number:
		return "ALREADY_ACTIVATED"
	## "Activate no more than twice each turn." (Pit Imp, the pump knights; CR 602.5b)
	if ab.restrictions.has("TWICE_EACH_TURN") and int(obj.marks.get("act_turn_" + str(ab.ability_id), -1)) == state.turn_number \
			and int(obj.marks.get("act_count_" + str(ab.ability_id), 0)) >= 2:
		return "ALREADY_ACTIVATED"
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
	_cast_source = src.object_id
	_act_x = 0
	_paid_by = []
	if _payment != null and _payment.x > 0:
		## {X} in an activated ability's cost: the player names X (extra.x), else as much as can be paid.
		var per := _payment.x
		var want := int(extra.get("x", _act_x_wanted))
		_payment.x = 0
		## (the targets were chosen for the X named then)
		if want < 0 and not ab.targets.is_empty():
			want = max_x_of_ability(player_id, src, ab)
		_act_paying = true
		if want < 0 and CostManager.AbilityCosts.counts(ab):
			want = max_x_of_ability(player_id, src, ab)
		_act_x = want if want >= 0 else max_x_for(player_id, _payment, per)
		_act_paying = false
		_payment.generic += _act_x * per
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


func _put_activated_on_stack() -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var obj: GameObject = state.objects.get(_cast_source)
	var ab: Ability = _ability_on(obj, _act_ability_id)
	if obj == null or ab == null or (obj.zone != EngineEnums.ZoneId.BATTLEFIELD and not (obj.zone == EngineEnums.ZoneId.GRAVEYARD and ab.restrictions.has("FROM_GRAVEYARD")) \
			and not (obj.zone == EngineEnums.ZoneId.HAND and ab.restrictions.has("FROM_HAND"))):
		r.error = "source gone"
		return r
	if _payment != null and not _payment.is_zero():
		r.error = "cost remaining"
		return r
	if summoning_sickness_blocks(obj, ab):
		r.error = "summoning sickness"
		return r
	## (whoever activates it pays for it and controls it, CR 602.2a)
	var player_id := int(state.awaiting.get("player_id", obj.controller_id)) if ab.restrictions.has("ANY_PLAYER") else (obj.controller_id if obj.controller_id >= 0 else obj.owner_id)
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
	costs.pay(obj, ab)
	costs.picks = {}
	costs.payer = -1
	costs.named = -1
	_act_cost_picks = {}
	if ab.restrictions.has("LOYALTY"):
		obj.loyalty_turn = state.turn_number
		note_fact(obj.controller_id, "loyalty")
	if ab.restrictions.has("BOAST"):
		obj.marks["boast_turn"] = state.turn_number
	if ab.restrictions.has("FORECAST"):
		obj.marks["forecast_turn"] = state.turn_number
	if ab.restrictions.has("ONCE_EACH_TURN"):
		obj.marks["act_turn_" + str(ab.ability_id)] = state.turn_number
	if ab.restrictions.has("TWICE_EACH_TURN"):
		var akey := "act_turn_" + str(ab.ability_id)
		if int(obj.marks.get(akey, -1)) != state.turn_number:
			obj.marks[akey] = state.turn_number
			obj.marks["act_count_" + str(ab.ability_id)] = 0
		obj.marks["act_count_" + str(ab.ability_id)] = int(obj.marks.get("act_count_" + str(ab.ability_id), 0)) + 1
	if ab.restrictions.has("EXHAUST") or ab.restrictions.has("POWER_UP"):
		obj.marks["exhausted_" + str(ab.ability_id)] = true
	var entry := StackEntry.new()
	entry.stack_id = state.next_stack_id
	state.next_stack_id += 1
	entry.ctx = {"x": _act_x, "sacrificed_power": int(obj.marks.get("sac_power", 0)), "sacrificed_toughness": int(obj.marks.get("sac_toughness", 0)), "sacrificed_mv": int(obj.marks.get("sac_mv", 0))}
	## What it is as its own cost takes it away ("{T}, Sacrifice ~: Destroy each nonland permanent with mana value equal to the number of
	## charge counters on ~"): last-known information (CR 608.2h).
	if not costs.paid.is_empty():
		entry.ctx["cost"] = costs.paid
		entry.ctx["amount"] = int(costs.paid.get("n", 0))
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
	(state.stack as MagicStack).push(entry)
	(state.stack as MagicStack).place_at(entry, _cast_base)
	state.log.append(EngineEnums.EventType.ABILITY_ACTIVATED, player_id, {
		object_id = obj.object_id,
		ability_id = str(ab.ability_id),
		stack_id = entry.stack_id,
	})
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
	if dec.link.begins_with("combat_unblocked:") and state.combat is CombatState:
		(state.combat as CombatState).damage_plans[dec.link.substr(17)] = accept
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
func cost_choices(object_id: int, ability_id: StringName, x: int = 0) -> Array:
	var obj: GameObject = state.objects.get(object_id) if state != null else null
	if obj == null or costs == null:
		return []
	return costs.choices(obj, _ability_on(obj, ability_id), x)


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
func _pay_attack_tax(pid: int, ids: Array, requested_defender: int, assigned: Dictionary, use_map: bool, picked: Array) -> Array:
	var kept: Array = []
	var bill := {}
	for raw in ids:
		var oid := int(raw)
		var defender := int(assigned[oid]) if use_map and assigned.has(oid) else requested_defender
		var owed := CombatRules.toll(self, state.objects.get(oid), "attack", defender)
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
	return {"mana": str(bill["mana"]) + str(owed["mana"]), "life": int(bill["life"]) + int(owed["life"])}


func _can_pay_bill(pid: int, bill: Dictionary) -> bool:
	return bill.is_empty() or ((str(bill["mana"]) == "" or can_afford(pid, ManaCost.parse(str(bill["mana"])))) and state.players[pid].life >= int(bill["life"]))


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
	state.log.append(EngineEnums.EventType.NOTE, pid, {"text": "Paid %s to %s." % [" and ".join(PackedStringArray(paid)), what]})


## Whether a creature must attack if able: its own line "~ attacks each combat if able", or a static of a permanent that gives it.
func _must_attack(obj: GameObject) -> bool:
	if obj == null or not (obj.definition is CardDefinition):
		return false
	## "~ attacks each combat if able.", "Target creature attacks this turn if able"
	if CombatRules.must(self, obj, "attack"):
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


## One entry per "add an additional {C}" static the player controls (Forsaken Monument).
func _extra_colorless_for(pid: int) -> Array:
	var out: Array = []
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	for oid in bf.sources():
		var o: GameObject = state.objects.get(oid)
		if o == null or o.controller_id != pid or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab != null and ab.kind == &"STATIC" and ab.speaks(o, "extra_colorless"):
				for _n in int(ab.static_spec["extra_colorless"]):
					out.append(1)
	return out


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
	if obj == null or not (obj.definition is CardDefinition) or (layers != null and layers.loses_abilities(state, obj)):
		return false
	var def := obj.definition as CardDefinition
	var t := def.oracle_text.to_lower().replace(def.name.to_lower(), "~").replace("this creature", "~")
	return t.contains(fragment)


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
		if o != null and o.controller_id == player_id and not o.tapped and _is_creature_now(o):
			out.append(int(oid))
	return out


## A permanent anywhere on the battlefield whose printed text contains `fragment` ("damage can't be prevented").
func _battlefield_text_has(fragment: String) -> bool:
	var bf: Zone = state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var o: GameObject = state.objects.get(oid)
		if o != null and o.definition is CardDefinition and (o.definition as CardDefinition).oracle_text.to_lower().contains(fragment):
			return true
	return false


## How many more attackers than one this creature can block: 1 for "can block an additional creature each combat",
## effectively unlimited for "can block any number of creatures".
func _extra_blocks(obj: GameObject) -> int:
	if obj == null:
		return 0
	## "~ can block any number of creatures this turn" / "... an additional creature this turn" (an effect, marked for the turn)
	if int(obj.marks.get("block_any_turn", -1)) == state.turn_number:
		return 99
	return CombatRules.more_blocks(self, obj) + (1 if int(obj.marks.get("block_extra_turn", -1)) == state.turn_number else 0)