class_name GameSession
extends RefCounted

const AiBlocks := preload("res://engine/session/ai_blocks.gd")

enum MatchStart {
	PRE_GAME,
	SHUFFLING,
	DRAWING_OPENING_HAND,
	MULLIGAN_DECISION,
	PUT_BACK,
	MAIN_GAME,
	## Before the opening hands: call heads or tails to decide who goes first (CR 103.1).
	COIN_FLIP,
}

var engine: RulesEngine
var db: CardDatabase
var view: TableView
var selected_id: String = ""
var pending_draw_anim: bool = false
var pending_draw_card: Dictionary = {}
var last_error: String = ""
var match_start: int = MatchStart.PRE_GAME
var put_back_remaining: int = 0
var kept: Dictionary = {}
var debug_enabled: bool = false
var debug_lines: PackedStringArray = PackedStringArray()
var last_seed: int = 1
var skip_ai: bool = false
var you_seat: int = 0
## True while an online guest's action runs as that seat (see as_seat): the host's history is left alone then.
var _swapped := false
## Online: the seat that must declare blockers now (-1 = nobody), and whose prompt (target / land) is open.
var blocks_seat: int = -1
## Online: cards a guest still has to put on the bottom after a mulligan (seat -> count).
var put_back_need: Dictionary = {}
var prompt_seat: int = 0
## Who calls the coin: you against the bot, the guest in an online match.
var flip_caller: int = 0
## True while the bot's attack is paused for you to declare blockers.
var awaiting_blocks: bool = false
## True while you are picking which creatures attack.
var choosing_attackers: bool = false
## When true you click your library to take the draw-step card instead of getting it automatically.
var manual_draw: bool = false
## When on, a coin flip decides who goes first before the opening hands are drawn.
var coin_flip: bool = false
var first_player: int = 0
var flip_called: bool = false
var coin_heads: bool = true
var you_called_heads: bool = true
## Play-by-play shown in the History panel.
var history := GameHistory.new()


func dbg(msg: String) -> void:
	debug_lines.append(msg)
	if debug_lines.size() > 40:
		debug_lines.remove_at(0)


func can_play() -> bool:
	return match_start == MatchStart.MAIN_GAME


func start_table_demo(seed: int = -1) -> void:
	start_with_demo(null, seed)


func start_imported(deck: NormalizedDeck, rows: Dictionary, seed: int = -1) -> void:
	start_with_demo(DemoSetup.imported_vs_talrand(deck, rows), seed)


## Prints (to the Godot Output panel, not History) the cards in your deck that have rules text the engine doesn't act on yet.
## A question the table is showing before something happens (see table.gd): target choices and the
## optional reveal / life payment of a land. Empty when there is none.
var target_prompt: Dictionary = {}
var land_prompt: Dictionary = {}
var target_pending: bool = false
## A person paying a cost that chooses ("Sacrifice a creature", "Discard a card"): {object_id, ability_id, choices, at, picks}.
## Each card is asked for in turn (RulesEngine.cost_choices); then the ability is activated with the picks.
var cost_prompt: Dictionary = {}


func _note_unread_cards() -> void:
	if db == null or engine == null:
		return
	var seen := {}
	var lines: Array = []
	for oid in engine.state.objects.keys():
		var obj: GameObject = engine.state.objects[oid]
		if obj == null or obj.owner_id != you_seat or obj.is_token or not (obj.definition is CardDefinition):
			continue
		var def := obj.definition as CardDefinition
		if seen.has(def.name):
			continue
		seen[def.name] = true
		var unread: Array = db.unread_lines(def)
		if not unread.is_empty():
			var first := str(unread[0])
			if first.length() > 70:
				first = first.substr(0, 67) + "..."
			lines.append("UNIMPLEMENTED_MECHANIC: %s — %s%s" % [def.name, first, " (+%d more)" % (unread.size() - 1) if unread.size() > 1 else ""])
	lines.sort()
	if lines.is_empty():
		return
	## Not shown in History any more (it buried the game log); the Godot Output panel has the list.
	print("[Aetherfold] %d cards have lines the engine doesn't read yet:" % lines.size())
	for l in lines:
		print("  " + str(l))


func start_with_demo(demo: DemoSetup, seed: int = -1) -> void:
	if seed < 0:
		seed = int(Time.get_unix_time_from_system()) ^ Time.get_ticks_usec()
		if seed == 0:
			seed = Time.get_ticks_msec()
	if demo == null:
		demo = DemoSetup.table_demo(seed)
	last_seed = seed
	debug_lines = PackedStringArray()
	db = demo.db
	engine = RulesEngine.new()
	engine.interactive_seats = [0, 1] if skip_ai else [0]  ## people answer their own choices on screen; the bot decides for itself
	match_start = MatchStart.SHUFFLING
	history.clear()
	## Everyone at the table clicks their own library for the draw step; online that includes the guest (seat 1).
	engine.manual_draw_seats = ([0, 1] if skip_ai else [you_seat]) if manual_draw else []
	engine.setup_demo(demo, FormatRules.commander_1v1_table(), seed)
	## Cards the card database didn't know are left out of the game; say so where the player can see it.
	if not demo.missing_cards.is_empty():
		engine.state.log.append(EngineEnums.EventType.NOTE, you_seat, {
			text = "Left out of the game (not found in the card database): %s." % ", ".join(demo.missing_cards)})
	_note_unread_cards()
	selected_id = ""
	pending_draw_anim = false
	pending_draw_card = {}
	put_back_remaining = 0
	kept = {0: false, 1: false}
	for p in engine.state.players:
		p.mulligan_count = 0
	var lib0: int = engine.library_size(0)
	var lib1: int = engine.library_size(1)
	dbg("Deck created: %d (library %d + commander 1)" % [lib0 + 1, lib0])
	dbg("Deck shuffled: true (seed %d)" % seed)
	if DemoSetup._scryfall() != null and bool(DemoSetup._scryfall().get("loaded")):
		dbg("Card source: Scryfall catalog")
	else:
		dbg("Card source: in-memory volunteer fallback")
	dbg("Rival library: %d + commander" % lib1)
	first_player = 0
	flip_called = false
	flip_caller = 1 if skip_ai else you_seat
	if coin_flip:
		match_start = MatchStart.COIN_FLIP
		rebuild_view()
		return
	_deal_opening_hands()


## Seven cards each, then the keep-or-mulligan step.
func _deal_opening_hands() -> void:
	match_start = MatchStart.DRAWING_OPENING_HAND
	engine.draw_n(0, 7)
	engine.draw_n(1, 7)
	dbg("Opening draw: 7")
	dbg("Library remaining: %d" % engine.library_size(0))
	dbg("Rival library remaining: %d" % engine.library_size(1))
	if not skip_ai:
		_bot_mulligans(1)
	kept[1] = not skip_ai
	match_start = MatchStart.MULLIGAN_DECISION
	rebuild_view()


## The bot's opening hand: a 7-card hand needs 2 to 5 lands to be kept, otherwise it mulligans (London mulligan: draw
## seven, put the extras on the bottom), up to three times. So the bot never starts stuck without lands or flooded.
const BOT_MIN_LANDS := 2
const BOT_MAX_LANDS := 5
const BOT_MAX_MULLIGANS := 3


func _bot_mulligans(seat: int) -> void:
	var n := 0
	while n < BOT_MAX_MULLIGANS and not _bot_keeps(seat):
		engine.return_hand_to_library(seat)
		engine.state.players[seat].mulligan_count += 1
		engine.draw_n(seat, 7)
		n += 1
	if n > 0:
		_bot_bottom(seat, n)
		history.add_note("%s mulligans to %d." % [str(engine.state.players[seat].name), 7 - n], "info")


func _bot_keeps(seat: int) -> bool:
	var lands := _bot_land_count(seat)
	return lands >= BOT_MIN_LANDS and lands <= BOT_MAX_LANDS


func _bot_land_count(seat: int) -> int:
	var n := 0
	for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, seat).object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.definition is CardDefinition and (o.definition as CardDefinition).is_land():
			n += 1
	return n


## Puts `n` cards from the bot's hand on the bottom: lands beyond four first, then the most expensive spells.
func _bot_bottom(seat: int, n: int) -> void:
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, seat)
	for _i in n:
		var lands := _bot_land_count(seat)
		var pick := 0
		var best := -1
		for oid in hand.object_ids:
			var o: GameObject = engine.state.objects.get(oid)
			if o == null or not (o.definition is CardDefinition):
				continue
			var d := o.definition as CardDefinition
			var score := 0
			if d.is_land():
				score = 100 if lands > 4 else -1  ## only excess lands are expendable
			else:
				score = int(d.cmc)
			if score > best:
				best = score
				pick = int(oid)
		if pick == 0:
			break
		engine.put_library_bottom(pick, seat)


## You call heads or tails; the coin decides who goes first (CR 103.1).
func call_coin(heads: bool, caller: int = -1) -> void:
	if match_start != MatchStart.COIN_FLIP or flip_called:
		return
	var who := caller if caller >= 0 else flip_caller
	var rng := RandomNumberGenerator.new()
	rng.seed = last_seed ^ 0x51ED
	coin_heads = rng.randf() < 0.5
	you_called_heads = heads  ## what the caller called
	first_player = who if coin_heads == heads else 1 - who
	flip_called = true
	dbg("Coin: %s, seat %d called %s, seat %d goes first" % ["heads" if coin_heads else "tails", who, "heads" if heads else "tails", first_player])
	rebuild_view()


## After the flip is shown: the winner takes the first turn, then the opening hands are drawn.
func finish_coin_flip() -> void:
	if match_start != MatchStart.COIN_FLIP or not flip_called:
		return
	if first_player != 0:
		var st := engine.state
		st.active_player_id = first_player
		st.priority_player_id = first_player
		st.awaiting = {player_id = first_player, type = &"priority"}
	_deal_opening_hands()


## Set when a permanent has several activated abilities and the table should show its pick menu.
var ability_menu_pending: int = 0


func submit(action: GameAction) -> SubmitResult:
	if engine == null or action == null:
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "no engine"
		last_error = bad.error
		return bad
	var t1 := Time.get_ticks_usec()
	var r: SubmitResult = engine.submit(action)
	_perf_add("engine.submit", t1)
	last_error = r.error if not r.ok else ""
	rebuild_view()
	return r


## The seat across the table (two seats).
func _other_seat() -> int:
	return 1 - you_seat


## Runs `fn` as if `seat` were the player at this table (an online guest's action, run on the host): the same code
## that plays your own turn plays theirs. The host's own view and history are rebuilt afterwards.
func as_seat(seat: int, fn: Callable) -> void:
	var saved := you_seat
	var was_swapped := _swapped
	you_seat = seat
	_swapped = true
	fn.call()
	_swapped = was_swapped
	you_seat = saved
	rebuild_view()


## A person decides for this seat: you, and in an online match (skip_ai) the other player too.
## Set by tools/sim_games.gd: both seats are played by the bot (nobody answers prompts on screen).
var all_bots: bool = false


func _is_human(pid: int) -> bool:
	return (pid == you_seat and not all_bots) or skip_ai


## Time spent (microseconds) and call counts per hot spot, for tools/sim_games.gd and the bug report: {name: [usec, calls]}.
static var perf: Dictionary = {}


static func _perf_add(name: String, started_usec: int) -> void:
	var row: Array = perf.get(name, [0, 0])
	row[0] = int(row[0]) + (Time.get_ticks_usec() - started_usec)
	row[1] = int(row[1]) + 1
	perf[name] = row


## The Override menu (TableOverrides): a one-line summary, and doing it. `caller` is the seat that asked (default: you).
func override_describe(op: Dictionary, caller: int = -1) -> String:
	return TableOverrides.describe(engine, op, you_seat if caller < 0 else caller)


func override_apply(op: Dictionary, caller: int = -1) -> String:
	var err := TableOverrides.apply(engine, op, you_seat if caller < 0 else caller)
	rebuild_view()
	return err


## The cards of one of your piles that an override can move: [{id, name, detail}], for the picker.
func override_pile(zone_name: String, seat: int = -1) -> Array:
	var out: Array = []
	var zone_id: int = TableOverrides.ZONE_BY_NAME.get(zone_name, -1)
	if zone_id < 0:
		return out
	var z: Zone = engine.state.zones.get_zone(zone_id, you_seat if seat < 0 else seat)
	if z == null:
		return out
	for oid in z.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.definition is CardDefinition:
			var d := o.definition as CardDefinition
			out.append({"id": o.object_id, "name": d.name, "detail": d.type_line + ("  %s" % d.mana_cost if d.mana_cost != "" else "")})
	out.sort_custom(func(a, b) -> bool: return str(a.name) < str(b.name))
	return out


func rebuild_view() -> void:
	if _bulk > 0:
		_view_dirty = true
		return
	_view_dirty = false
	var t0 := Time.get_ticks_usec()
	pending_draw_anim = draw_waiting()
	if not _swapped:
		var th := Time.get_ticks_usec()
		history.pump(engine, you_seat, match_start == MatchStart.MAIN_GAME)
		_perf_add("history.pump", th)
	view = TableView.from_engine(engine, self)
	_stamp_unsupported(view)
	_perf_add("rebuild_view", t0)


## Rules text the game does not act on, per card name (read once; the engine's definitions never change mid-game).
var _unsupported_cache: Dictionary = {}


## The lines of a card's text the engine can't carry out ([] for a fully read card).
func unsupported_lines(def: CardDefinition) -> Array:
	if def == null or db == null:
		return []
	var key := def.name
	if not _unsupported_cache.has(key):
		_unsupported_cache[key] = db.unread_lines(def)
	return _unsupported_cache[key]


## Marks every visible card whose text the game can't fully play, so nobody wonders why a card "did nothing" (AUDIT-007).
## A card dict gets `unsupported: [lines]`; cards with nothing unread are left alone. Hidden and masked cards are skipped.
func _stamp_unsupported(v: TableView) -> void:
	if v == null or engine == null or engine.state == null or db == null:
		return
	for side_info in [[v.you, false], [v.rival, true]]:
		var side: Dictionary = side_info[0]
		var is_rival: bool = side_info[1]
		for key in ["creatures", "noncreatures", "lands", "hand", "command", "graveyard_cards", "exile_cards"]:
			for c in side.get(key, []):
				var card: Dictionary = c
				if bool(card.get("hidden", false)) or bool(card.get("masked", false)) or (key == "hand" and is_rival):
					continue
				var obj: GameObject = engine.state.objects.get(int(str(card.get("id", "0"))))
				if obj == null or not (obj.definition is CardDefinition):
					continue
				var lines := unsupported_lines(obj.definition as CardDefinition)
				if not lines.is_empty():
					card["unsupported"] = lines
	for c2 in v.stack:
		var obj2: GameObject = engine.state.objects.get(int(str((c2 as Dictionary).get("id", "0"))))
		if obj2 != null and obj2.definition is CardDefinition:
			var l2 := unsupported_lines(obj2.definition as CardDefinition)
			if not l2.is_empty():
				(c2 as Dictionary)["unsupported"] = l2


## True while it is your turn and you still have to click your library for the turn's card.
func draw_waiting() -> bool:
	return engine != null and engine.state != null and engine.state.draw_pending and engine.state.active_player_id == you_seat


func keep_hand(player_id: int) -> void:
	## Online, the other player may still be deciding while this one is putting cards back.
	if match_start != MatchStart.MULLIGAN_DECISION and not (skip_ai and match_start == MatchStart.PUT_BACK):
		return
	if int(put_back_need.get(player_id, 0)) > 0 or bool(kept.get(player_id, false)):
		return
	var n := 0
	if player_id >= 0 and player_id < engine.state.players.size():
		n = engine.state.players[player_id].mulligan_count
	if n > 0:
		if player_id == 0:
			put_back_remaining = n
			match_start = MatchStart.PUT_BACK
			dbg("Keep after %d mulligan(s): put %d on bottom" % [n, n])
			rebuild_view()
			return
		if skip_ai:
			## An online guest picks their own cards to put on the bottom (see put_back_for).
			put_back_need[player_id] = n
			rebuild_view()
			return
		_auto_put_back(player_id, n)
	_mark_kept(player_id)


func take_mulligan(player_id: int) -> void:
	if match_start != MatchStart.MULLIGAN_DECISION and not (skip_ai and match_start == MatchStart.PUT_BACK):
		return
	if bool(kept.get(player_id, false)) or int(put_back_need.get(player_id, 0)) > 0:
		return
	if player_id < 0 or player_id >= engine.state.players.size():
		return
	engine.return_hand_to_library(player_id)
	engine.state.players[player_id].mulligan_count += 1
	engine.draw_n(player_id, 7)
	dbg("Mulligan %d" % engine.state.players[player_id].mulligan_count)
	dbg("Drew new 7. Library remaining: %d" % engine.library_size(player_id))
	rebuild_view()


func put_back_card(object_id: int) -> void:
	if match_start != MatchStart.PUT_BACK or put_back_remaining <= 0:
		return
	var moved: GameObject = engine.put_library_bottom(object_id, 0)
	if moved == null:
		return
	put_back_remaining -= 1
	dbg("Bottom: %s. Remaining to put back: %d" % [
		(moved.definition as CardDefinition).name if moved.definition is CardDefinition else "?",
		put_back_remaining,
	])
	if put_back_remaining <= 0:
		_mark_kept(0)
	else:
		rebuild_view()


## Online guest: put a chosen card on the bottom of the library after a mulligan; when enough are back, the hand is kept.
func put_back_for(seat: int, object_id: int) -> void:
	if int(put_back_need.get(seat, 0)) <= 0:
		return
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null or obj.zone != EngineEnums.ZoneId.HAND or obj.owner_id != seat:
		return
	if engine.put_library_bottom(object_id, seat) == null:
		return
	put_back_need[seat] = int(put_back_need[seat]) - 1
	if int(put_back_need[seat]) <= 0:
		put_back_need.erase(seat)
		_mark_kept(seat)
	else:
		rebuild_view()


func _auto_put_back(player_id: int, n: int) -> void:
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id)
	if hand == null:
		return
	var ids: Array = hand.object_ids.duplicate()
	var put := mini(n, ids.size())
	for i in put:
		engine.put_library_bottom(int(ids[ids.size() - 1 - i]), player_id)


func _mark_kept(player_id: int) -> void:
	kept[player_id] = true
	if bool(kept.get(0, false)) and bool(kept.get(1, false)):
		match_start = MatchStart.MAIN_GAME
		_opening_hand_to_battlefield()
		dbg("GAME_READY. Hand %d, library %d" % [engine.hand_size(0), engine.library_size(0)])
		## The rival won the flip: it plays its first turn before you get yours.
		if first_player != you_seat and not skip_ai and engine.state.active_player_id == first_player:
			history.add_note("Talrand won the flip and goes first.", "info")
			rebuild_view()
			_finish_bot_turn(first_player)
	rebuild_view()


## The open question for `seat` as plain data, or {} when there is none: {kind, title, sub, options, cancel, faces, sig}.
## Kinds: "land" (reveal / pay life), "target" (the target picker) and "decision" (an engine choice). The table draws
## it as a pick screen; an online guest's table draws the same data from its view (TableView.you_prompt).
func prompt_for(seat: int) -> Dictionary:
	if engine == null or engine.state == null:
		return {}
	var cat = TableView._catalog()
	if not land_prompt.is_empty() and prompt_seat == seat:
		var q: Dictionary = land_prompt
		return {
			"kind": "land", "title": str(q.get("text", "")), "sub": "", "cancel": "", "faces": [],
			"options": [{"value": true, "label": str(q.get("yes", "Yes"))}, {"value": false, "label": str(q.get("no", "No"))}],
			"sig": "land:%s" % str(q.get("object_id")),
		}
	if not cost_prompt.is_empty() and prompt_seat == seat:
		return _cost_prompt_data()
	if not target_prompt.is_empty() and prompt_seat == seat:
		var tp: Dictionary = target_prompt
		var topts: Array = []
		for o in tp.get("options", []):
			## target_kind: "card" (on the table: the table highlights it and a click on it picks it), "player" or "spell".
			topts.append({"value": int(o.get("id")), "label": o.get("label", ""), "detail": o.get("detail", ""), "mine": o.get("mine", true),
				"target_kind": str(o.get("kind", "card"))})
		var ttitle := str(tp.get("title", "Choose a target"))
		var tsub := str(tp.get("sub", ""))
		return {"kind": "target", "title": ttitle, "sub": tsub, "options": topts, "cancel": "Cancel", "faces": [],
			"sig": "target:%s:%d" % [ttitle + tsub, topts.size()]}
	if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and int(engine.state.awaiting.get("player_id", -1)) == seat \
			and engine.state.pending_decision is PlayerDecision:
		var dec := engine.state.pending_decision as PlayerDecision
		## Dividing damage: combat damage among blockers, or a divided-damage spell's split.
		if dec.kind == &"DISTRIBUTE":
			var dist_opts: Array = []
			for cand in dec.candidates:
				var ci: Dictionary = dec.info.get(str(cand), {})
				dist_opts.append({"value": int(cand), "label": str(ci.get("label", cand)), "detail": str(ci.get("detail", "")), "lethal": int(ci.get("lethal", 0)), "player": bool(ci.get("player", false))})
			var sub := "Place all %d points%s." % [dec.total, " (at most %d targets)" % dec.max_targets if dec.max_targets > 0 else ""]
			return {"kind": "distribute", "title": dec.prompt, "sub": sub, "options": dist_opts, "total": dec.total, "max_targets": dec.max_targets,
				"default": dec.info.get("default", {}), "cancel": "Split it for me", "faces": [],
				"sig": "distribute:%d:%s" % [dec.decision_id, dec.link]}
		var faces: Array = []
		for sid in dec.show_ids:
			var so: GameObject = engine.state.objects.get(int(sid))
			if so != null:
				faces.append(TableView._card_dict(engine, so, cat))
		var dopts: Array = []
		var cancel := ""
		if dec.kind == &"OPTIONAL_YES_NO":
			dopts = [{"value": true, "label": "Yes"}, {"value": false, "label": "No"}]
		else:
			for cand in dec.candidates:
				var info: Dictionary = dec.info.get(str(cand), {})
				var opt := {"value": cand, "label": str(info.get("label", cand)), "detail": str(info.get("detail", ""))}
				var co: GameObject = engine.state.objects.get(int(cand)) if (cand is int) else null
				if co != null and co.definition is CardDefinition:
					opt["card"] = TableView._card_dict(engine, co, cat)
				dopts.append(opt)
			if dec.optional:
				cancel = "Skip"
		## A question may carry what the ability does after its first line ("Raging Regisaur: choose a target." then its text).
		var prompt_lines := dec.prompt.split("\n", false, 1)
		return {"kind": "decision", "title": str(prompt_lines[0]) if prompt_lines.size() > 0 else "Choose", "sub": str(prompt_lines[1]) if prompt_lines.size() > 1 else "", "options": dopts,
			"cancel": cancel, "faces": faces, "sig": "decision:%d:%s:%s" % [dec.decision_id, dec.link, dec.prompt]}
	return {}


## An answer to prompt_for(): `value` is the picked option, or null to cancel / skip. Runs as `seat`.
func answer_prompt(seat: int, kind: String, value: Variant) -> void:
	as_seat(seat, func() -> void:
		match kind:
			"land":
				answer_land(bool(value))
			"target":
				if value == null:
					cancel_target()
				else:
					choose_target(int(value))
			"cost":
				if value == null:
					cancel_cost()
				else:
					choose_cost(int(value))
			"distribute":
				if engine.state.mode != EngineEnums.EngineMode.AWAITING_DECISION or int(engine.state.awaiting.get("player_id", -1)) != seat:
					return
				var da := GameAction.new()
				da.player_id = seat
				if value is Dictionary:
					da.kind = GameAction.Kind.SUBMIT_DECISION
					da.extra = {split = value}
				else:
					da.kind = GameAction.Kind.DECLINE_DECISION
				var dr := submit(da)
				if dr.ok:
					resolve_stack_then_yield()
				else:
					last_error = dr.error
			"decision":
				if engine.state.mode != EngineEnums.EngineMode.AWAITING_DECISION or int(engine.state.awaiting.get("player_id", -1)) != seat:
					return
				var dec := engine.state.pending_decision as PlayerDecision
				var a := GameAction.new()
				a.player_id = seat
				if value == null:
					a.kind = GameAction.Kind.DECLINE_DECISION
				elif dec != null and dec.kind == &"OPTIONAL_YES_NO":
					a.kind = GameAction.Kind.SUBMIT_DECISION if bool(value) else GameAction.Kind.DECLINE_DECISION
				else:
					a.kind = GameAction.Kind.SUBMIT_DECISION
					a.extra = {choice = value}
				if submit(a).ok:
					resolve_stack_then_yield()
	)


func prompt_text() -> String:
	if engine == null or engine.state == null:
		return ""
	if engine.is_over():
		if engine.state.winners.has(you_seat):
			return "You won."
		return "You lost."
	if not can_play():
		return "Keep or Mulligan first."
	if choosing_attackers:
		return "Declare attackers — double-click each creature to send in (summoning-sick ones can't attack), then right-click one and choose Attack, or press Attack."
	if awaiting_blocks:
		return "Blocking — click one of your creatures, then the attacker it should block. Confirm blocks when done."
	if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
		if engine.state.pending_decision is PlayerDecision:
			var asked := (engine.state.pending_decision as PlayerDecision).prompt
			if asked != "":
				return asked
		return "A choice is waiting."
	if engine.state.stack != null and engine.state.stack is MagicStack and not (engine.state.stack as MagicStack).is_empty():
		if _awaiting_id() == 0:
			return "Something is on the stack. Pass to resolve, or cast an instant."
		return "Waiting on the opponent."
	if engine.state.step == EngineEnums.Step.DECLARE_ATTACKERS and engine.state.active_player_id == 0:
		var n: int = engine.legal_attacker_ids(0).size()
		if n > 0:
			return "Combat — Attack with %d creature(s), or Pass to skip." % n
		return "Combat — no one can attack. Pass."
	if engine.state.active_player_id == 0 and (
		engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2
	):
		return "Your turn. Play a land, cast, Attack, or End turn."
	if engine.state.active_player_id != 0:
		return "Talrand's turn."
	return "Pass to continue."


func play_land(object_id: int, etb_choice: int = -1) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	## Lands with "you may reveal a card / pay N life, otherwise it enters tapped": ask first.
	if etb_choice < 0:
		var q := _land_question(object_id)
		if not q.is_empty():
			land_prompt = q
			prompt_seat = you_seat
			var wait := SubmitResult.new()
			wait.ok = true
			target_pending = true
			return wait
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = you_seat
	a.object_id = object_id
	engine.state.zones.etb_choice = etb_choice
	var r: SubmitResult = submit(a)
	engine.state.zones.etb_choice = -1
	if r.ok:
		resolve_stack_then_yield()
	return r


func _land_question(object_id: int) -> Dictionary:
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null or not (obj.definition is CardDefinition):
		return {}
	var def := obj.definition as CardDefinition
	var rule := EtbRules.parse(def)
	var kind := str(rule.get("kind", ""))
	if kind == "REVEAL":
		var hand: Array = []
		for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, you_seat).object_ids:
			if int(oid) != object_id:
				hand.append(engine.state.objects.get(oid))
		if not EtbRules._any_has(hand, rule.get("types", [])):
			return {}
		return {"object_id": object_id, "name": def.name, "kind": kind,
			"text": "Reveal a %s card from your hand so %s enters untapped?" % [" or ".join(PackedStringArray(rule.get("types", []))), def.name],
			"yes": "Reveal", "no": "Enter tapped"}
	if kind == "PAY_LIFE":
		var n := int(rule.get("n", 0))
		if int(engine.state.players[you_seat].life) <= n:
			return {}
		return {"object_id": object_id, "name": def.name, "kind": kind,
			"text": "Pay %d life so %s enters untapped? (You have %d.)" % [n, def.name, int(engine.state.players[you_seat].life)],
			"yes": "Pay %d life" % n, "no": "Enter tapped"}
	return {}


func answer_land(accept: bool) -> SubmitResult:
	var q := land_prompt
	land_prompt = {}
	target_pending = false
	if q.is_empty():
		return SubmitResult.new()
	return play_land(int(q.get("object_id", 0)), 1 if accept else 0)


func cast_auto(player_id: int, object_id: int, extra: Dictionary = {}) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	var a := GameAction.new()
	a.kind = GameAction.Kind.CAST_SPELL
	a.player_id = player_id
	a.object_id = object_id
	a.extra = {auto_pay = true}
	for k in extra.keys():
		a.extra[k] = extra[k]
	var r := submit(a)
	if not r.ok:
		return r
	if engine.state.mode == EngineEnums.EngineMode.CASTING:
		var chosen: SubmitResult = _choose_target_auto(player_id)
		var picked := chosen != null
		if picked:
			r = chosen
		if target_pending:
			rebuild_view()
			return r
		if not picked:
			var cancel_t := GameAction.new()
			cancel_t.kind = GameAction.Kind.CANCEL_CAST
			cancel_t.player_id = player_id
			submit(cancel_t)
			r.ok = false
			r.error = "no legal target"
			return r
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS:
		var cancel := GameAction.new()
		cancel.kind = GameAction.Kind.CANCEL_CAST
		cancel.player_id = player_id
		submit(cancel)
		r.ok = false
		r.error = "Can't pay that."
		return r
	if r.ok and player_id == you_seat:
		resolve_stack_then_yield()
	return r


## Everything the player can do with one card right now, for the table's pick menu:
## [{label, detail, kind: "cast"|"special"|"ability", extra | action | ability_id}].
## Casting ways are only listed when payable (mana colors, convoke, delve, life for Phyrexian symbols).
func card_menu(object_id: int) -> Array:
	var out: Array = []
	if engine == null or not can_play():
		return out
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null:
		return out
	var castable_now := false
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga != null and ga.kind == GameAction.Kind.CAST_SPELL and ga.object_id == object_id:
			castable_now = true
	if castable_now:
		for o in engine.kw.affordable_options(you_seat, obj):
			var od: Dictionary = o
			out.append({"label": str(od.label), "detail": str(od.detail), "kind": "cast", "extra": od.extra})
	for act2 in engine.kw.special_actions(you_seat):
		var sa := act2 as GameAction
		if sa != null and sa.object_id == object_id:
			out.append({"label": str(sa.extra.get("label", "Action")), "detail": str(sa.extra.get("detail", "")), "kind": "special", "action": sa})
	if obj.zone == EngineEnums.ZoneId.BATTLEFIELD and obj.controller_id == you_seat:
		out.append_array(_ability_entries(obj))
	elif obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		## "Any player may activate this ability." on another player's permanent (CR 602.2).
		for e in _ability_entries(obj):
			var ab: Ability = engine._ability_on(obj, StringName(str((e as Dictionary).get("ability_id", ""))))
			if ab != null and ab.restrictions.has("ANY_PLAYER"):
				out.append(e)
	return out


## Ids (as strings) of your permanents with an activated ability you can use right now (legal, and the mana is there),
## found in one pass over the legal actions: the table marks them so it's clear which cards have something to do.
func active_ability_ids() -> Dictionary:
	var out := {}
	if engine == null or not can_play():
		return out
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga == null or out.has(str(ga.object_id)):
			continue
		var manual_mana := ga.kind == GameAction.Kind.ACTIVATE_MANA_ABILITY and engine._consumes_cards(ga.object_id, ga.ability_id)
		if ga.kind != GameAction.Kind.ACTIVATE_ABILITY and not manual_mana:
			continue
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		var ab: Ability = engine._ability_on(obj, ga.ability_id) if obj != null else null
		if ab == null:
			continue
		var mc := engine.costs.mana_cost(ab)
		if mc.is_zero() or engine.can_afford(you_seat, mc):
			out[str(ga.object_id)] = true
	return out


## True when card_menu has something the player can actually pick (unavailable abilities are listed too, greyed out).
func can_use(object_id: int) -> bool:
	for e in card_menu(object_id):
		if not bool((e as Dictionary).get("disabled", false)):
			return true
	return false


## Plain words for RulesEngine._activation_reason, shown under an ability that can't be activated right now.
const ACTIVATION_WORDS := {
	"SUMMONING_SICKNESS": "Summoning sick: its {T} ability works once it has been yours since the start of your turn",
	"TAPPED": "It's tapped",
	"CANNOT_PAY": "You can't pay its cost right now",
	"NOT_SORCERY_SPEED": "Only in your main phase, with nothing on the stack",
	"LOYALTY_USED": "This planeswalker already used a loyalty ability this turn",
	"NOT_YOUR_TURN": "Only during your turn",
	"ALREADY_ACTIVATED": "Only once each turn, and it was used",
	"CONDITION_NOT_MET": "Its condition isn't met",
	"NO_CITYS_BLESSING": "Needs the city's blessing",
	"CANT_BE_ACTIVATED": "Another card stops it from being activated",
	"NOT_ENOUGH_LANDS": "You don't control enough lands",
	"NOT_BOASTABLE": "Only if it attacked this turn, once",
	"EXHAUSTED": "Exhaust: it was already used",
	"NOT_MAX_SPEED": "Only at max speed",
	"NOT_YOUR_PRIORITY": "Wait until it's your priority",
	"NOT_CONTROLLER": "You don't control it",
	"FROM_HAND": "Activated from your hand, not the battlefield",
	"NOT_IN_GRAVEYARD": "Works only while the card is in your graveyard",
}


## One card-menu entry for every activated ability of `obj` (and every mana ability automatic payment won't use: "Sacrifice a
## creature: Add {C}{C}"). Usable ones say what they cost and do; the others are greyed out with the reason.
func _ability_entries(obj: GameObject) -> Array:
	var out: Array = []
	var legal := {}
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga != null and ga.object_id == obj.object_id and (ga.kind == GameAction.Kind.ACTIVATE_ABILITY or ga.kind == GameAction.Kind.ACTIVATE_MANA_ABILITY):
			legal[str(ga.ability_id)] = true
	for a in engine._active_abilities(obj):
		var ab := a as Ability
		if ab == null or ab.unparsed:
			continue
		var manual_mana := ab.is_mana() and engine._consumes_cards(obj.object_id, ab.ability_id)
		if not ab.is_activated() and not manual_mana:
			continue
		var label := ab.text if ab.text != "" else "%s: %s" % [engine._cost_text(ab), "Add mana" if manual_mana else "Activate"]
		var entry := {"label": label, "kind": "mana" if manual_mana else "ability", "ability_id": str(ab.ability_id)}
		var why := ""
		if not legal.has(str(ab.ability_id)):
			var code: String = engine._activation_reason(obj, ab)
			why = str(ACTIVATION_WORDS.get(code, "Can't be activated right now (%s)" % code.to_lower().replace("_", " ")))
		else:
			var mc := engine.costs.mana_cost(ab)
			if not mc.is_zero() and not engine.can_afford(you_seat, mc):
				why = "Not enough mana: it costs %s" % mc.to_text()
		if why != "":
			entry["kind"] = "unavailable"
			entry["disabled"] = true
			entry["detail"] = why
		else:
			entry["detail"] = _ability_facts(obj, ab)
		out.append(entry)
	return out


## "Cost: {2}, {T} · choose 1 target · uses the stack" for a usable ability.
func _ability_facts(obj: GameObject, ab: Ability) -> String:
	var parts := PackedStringArray()
	var cost: String = engine._cost_text(ab)
	if cost != "":
		parts.append("Cost: " + cost)
	for cc in engine.cost_choices(obj.object_id, ab.ability_id):
		parts.append("you choose what to %s" % str((cc as Dictionary).get("verb", "use")))
	if not ab.targets.is_empty():
		parts.append("choose %d target%s" % [ab.targets.size(), "" if ab.targets.size() == 1 else "s"])
	parts.append("mana ability: no stack" if ab.is_mana() else "uses the stack (players can respond)")
	return " · ".join(parts)


## Runs one entry from card_menu().
func run_card_entry(object_id: int, entry: Dictionary) -> SubmitResult:
	match str(entry.get("kind", "")):
		"cast":
			return cast_auto(you_seat, object_id, entry.get("extra", {}))
		"land":
			return play_land(object_id)
		"special":
			var r: SubmitResult = submit(entry.action as GameAction)
			if r.ok:
				resolve_stack_then_yield()
			return r
		"ability":
			return activate_ability(object_id, StringName(str(entry.get("ability_id", ""))))
		"mana":
			return activate_mana_ability(object_id, StringName(str(entry.get("ability_id", ""))))
	var bad := SubmitResult.new()
	bad.ok = false
	## A greyed-out entry (an ability that can't be activated now) says why.
	bad.error = str(entry.get("detail", "")) if bool(entry.get("disabled", false)) else "Unknown choice."
	last_error = bad.error
	return bad


## Cards in your graveyard or exile that can be cast (flashback, escape, retrace, suspend-style plays), each with its ways.
func zone_menu(zone_id: int) -> Array:
	var out: Array = []
	if engine == null or not can_play():
		return out
	var z: Zone = engine.state.zones.get_zone(zone_id, you_seat)
	if z == null:
		return out
	var legal := {}
	var land_plays := {}
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga != null and ga.kind == GameAction.Kind.CAST_SPELL:
			legal[ga.object_id] = true
		elif ga != null and ga.kind == GameAction.Kind.PLAY_LAND:
			land_plays[ga.object_id] = true
	for oid in z.object_ids:
		var obj: GameObject = engine.state.objects.get(oid)
		var d: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
		if legal.has(oid):
			for o in engine.kw.affordable_options(you_seat, obj):
				var od: Dictionary = o
				out.append({"label": "%s — %s" % [d.name if d != null else "Card", str(od.label)], "detail": str(od.detail), "kind": "cast", "extra": od.extra, "object_id": oid})
		## A land that may be played from here (for example one exiled with "you may play it this turn").
		if land_plays.has(oid):
			out.append({"label": "%s — Play land" % (d.name if d != null else "Land"), "detail": "Play it from this pile as your land drop", "kind": "land", "object_id": oid})
		## Special actions from this zone: encore, eternalize, embalm, unearth, scavenge, plot casts ...
		for act in engine.kw.special_actions(you_seat):
			var sa := act as GameAction
			if sa != null and sa.object_id == oid:
				out.append({"label": "%s — %s" % [d.name if d != null else "Card", str(sa.extra.get("label", "Action"))], "detail": str(sa.extra.get("detail", "")), "kind": "special", "action": sa, "object_id": oid})
		## Abilities that work from the graveyard ("{2}, Exile ~ from your graveyard: Draw a card.", CR 113.6k).
		if obj != null and zone_id == EngineEnums.ZoneId.GRAVEYARD:
			for a in engine._active_abilities(obj):
				var gab := a as Ability
				if gab == null or not gab.is_activated() or not gab.restrictions.has("FROM_GRAVEYARD"):
					continue
				var gentry := {"label": "%s — %s" % [d.name if d != null else "Card", gab.text if gab.text != "" else "Activate"], "kind": "ability",
					"ability_id": str(gab.ability_id), "object_id": oid}
				var gwhy: String = engine._activation_reason(obj, gab)
				var gmc := engine.costs.mana_cost(gab)
				if gwhy != "LEGAL":
					gentry["kind"] = "unavailable"
					gentry["disabled"] = true
					gentry["detail"] = str(ACTIVATION_WORDS.get(gwhy, "Can't be activated right now (%s)" % gwhy.to_lower().replace("_", " ")))
				elif not gmc.is_zero() and not engine.can_afford(you_seat, gmc):
					gentry["kind"] = "unavailable"
					gentry["disabled"] = true
					gentry["detail"] = "Not enough mana: it costs %s" % gmc.to_text()
				else:
					gentry["detail"] = _ability_facts(obj, gab)
				out.append(gentry)
	return out


## There is no target picker on the table yet, so the game picks for you: harmful spells and
## abilities go at the rival (their player, else their biggest creature), helpful ones at you.
## Returns null when there is no legal target.
func _choose_target_auto(player_id: int) -> SubmitResult:
	var hostile := _pending_is_hostile()
	var last: SubmitResult = null
	## One slot per pass: a spell with two targets ("fights another target creature") asks again.
	var guard := 0
	while engine.state.mode == EngineEnums.EngineMode.CASTING and guard < 4:
		guard += 1
		var slot := engine._cast_targets.size()
		var slot_dict: Dictionary = {}
		if slot < engine._cast_queries.size() and engine._cast_queries[slot] is Dictionary:
			slot_dict = engine._cast_queries[slot]
		var slot_hostile := TargetingManager.slot_hostile(slot_dict, hostile)
		var best: GameAction = null
		var best_score := -1000000
		var cand_ids: Array = []
		for act in engine.legal_actions(player_id):
			var ga := act as GameAction
			if ga == null or ga.kind != GameAction.Kind.CHOOSE_TARGETS or ga.targets.is_empty():
				continue
			cand_ids.append(int(ga.targets[0]))
			var sc := _target_score(int(ga.targets[0]), player_id, slot_hostile)
			if sc > best_score:
				best_score = sc
				best = ga
		if best == null:
			return null
		## You choose your own targets; with a single legal one there is nothing to choose.
		if player_id == you_seat and not all_bots and cand_ids.size() > 1:
			_open_target_prompt(cand_ids, slot, slot_hostile)
			var wait := SubmitResult.new()
			wait.ok = true
			return wait
		best.extra = {auto_pay = true}
		last = submit(best)
		if last == null or not last.ok:
			return last
	return last


func _open_target_prompt(cand_ids: Array, slot: int, hostile: bool) -> void:
	var src: GameObject = engine.state.objects.get(engine._cast_source)
	var src_name := (src.definition as CardDefinition).name if src != null and src.definition is CardDefinition else "the ability"
	var options: Array = []
	cand_ids.sort_custom(func(a, b) -> bool: return _target_score(int(a), you_seat, hostile) > _target_score(int(b), you_seat, hostile))
	for tid in cand_ids:
		options.append(_target_option(int(tid)))
	var total: int = engine._cast_queries.size()
	## What the spell does, so it is clear whether the pick is for damage, healing, a counter ...
	var what := ""
	if src != null and src.definition is CardDefinition:
		what = (src.definition as CardDefinition).oracle_text.replace((src.definition as CardDefinition).name, "~")
		what = what.replace("~", src_name)
		if what.length() > 240:
			what = what.substr(0, 237) + "..."
	var steps := "Target %d of %d" % [slot + 1, total] if total > 1 else ""
	target_prompt = {
		"title": "Choose a target for %s" % src_name,
		"sub": (steps + "\n" if steps != "" else "") + what,
		"options": options,
	}
	target_pending = true
	prompt_seat = you_seat


func _target_option(tid: int) -> Dictionary:
	var pid := TargetingManager.decode_player(tid)
	if pid >= 0:
		var you := pid == you_seat
		return {"id": tid, "label": "You" if you else str(engine.state.players[pid].name), "detail": "Player · %d life" % int(engine.state.players[pid].life), "kind": "player", "mine": you}
	if engine.state.stack is MagicStack:
		for e in (engine.state.stack as MagicStack).entries:
			var entry := e as StackEntry
			if entry != null and entry.stack_id == tid:
				var so: GameObject = engine.state.objects.get(entry.object_id if entry.kind == StackEntry.Kind.SPELL else entry.source_id)
				var nm := (so.definition as CardDefinition).name if so != null and so.definition is CardDefinition else "Spell"
				var what_kind := "Spell on the stack"
				if entry.kind == StackEntry.Kind.ACTIVATED:
					what_kind = "Activated ability on the stack"
				elif entry.kind == StackEntry.Kind.TRIGGERED:
					what_kind = "Triggered ability on the stack"
				return {"id": tid, "label": nm, "detail": what_kind, "kind": "spell", "mine": entry.controller_id == you_seat}
	var obj: GameObject = engine.state.objects.get(tid)
	if obj == null or not (obj.definition is CardDefinition):
		return {"id": tid, "label": "Unknown", "detail": "", "kind": "card", "mine": false}
	var def := obj.definition as CardDefinition
	var detail := def.type_line
	if engine.is_creature_now(obj):
		detail += "  %d/%d" % [engine.power_of(obj), engine.toughness_of(obj)]
	if obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		detail += "  (in a graveyard)"
	return {"id": tid, "label": def.name, "detail": detail, "kind": "card", "mine": obj.controller_id == you_seat, "object_id": obj.object_id}


## The player clicked a target in the picker.
func choose_target(tid: int) -> SubmitResult:
	target_prompt = {}
	target_pending = false
	var a := GameAction.new()
	a.kind = GameAction.Kind.CHOOSE_TARGETS
	a.player_id = you_seat
	a.object_id = engine._cast_source
	a.targets = [tid]
	a.extra = {auto_pay = true}
	var r: SubmitResult = submit(a)
	if not r.ok:
		last_error = r.error
		_cancel_pending_cast()
		rebuild_view()
		return r
	if engine.state.mode == EngineEnums.EngineMode.CASTING:
		_choose_target_auto(you_seat)
		if target_pending:
			rebuild_view()
			return r
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
		_cancel_pending_cast()
		r.ok = false
		r.error = "Can't pay that."
		last_error = r.error
		rebuild_view()
		return r
	resolve_stack_then_yield()
	return r


func cancel_target() -> void:
	target_prompt = {}
	target_pending = false
	_cancel_pending_cast()
	rebuild_view()


## The player picked a card for the cost being chosen (see cost_prompt). When every choosing cost has its cards, the ability is
## activated with them (the engine checks each pick again as it pays).
func choose_cost(card_id: int) -> SubmitResult:
	var wait := SubmitResult.new()
	wait.ok = true
	if cost_prompt.is_empty():
		wait.ok = false
		wait.error = "Nothing to choose."
		return wait
	var choices: Array = cost_prompt["choices"]
	var ch: Dictionary = choices[int(cost_prompt["at"])]
	if not (ch["candidates"] as Array).has(card_id):
		wait.ok = false
		wait.error = "That can't pay this cost."
		last_error = wait.error
		return wait
	var picks: Dictionary = cost_prompt["picks"]
	var got: Array = picks.get(str(ch["index"]), [])
	if not got.has(card_id):
		got.append(card_id)
	picks[str(ch["index"])] = got
	if got.size() < int(ch["need"]):
		rebuild_view()
		return wait
	cost_prompt["at"] = int(cost_prompt["at"]) + 1
	if int(cost_prompt["at"]) < choices.size():
		rebuild_view()
		return wait
	var oid := int(cost_prompt["object_id"])
	var aid := StringName(str(cost_prompt["ability_id"]))
	var for_mana := bool(cost_prompt.get("mana", false))
	cost_prompt = {}
	if for_mana:
		return activate_mana_ability(oid, aid, picks)
	return activate_ability(oid, aid, picks)


func cancel_cost() -> void:
	cost_prompt = {}
	rebuild_view()


## The cost question as pick-screen data (see prompt_for).
func _cost_prompt_data() -> Dictionary:
	var choices: Array = cost_prompt["choices"]
	var ch: Dictionary = choices[int(cost_prompt["at"])]
	var got: Array = (cost_prompt["picks"] as Dictionary).get(str(ch["index"]), [])
	var src: GameObject = engine.state.objects.get(int(cost_prompt["object_id"]))
	var src_name := (src.definition as CardDefinition).name if src != null and src.definition is CardDefinition else "the ability"
	var ab: Ability = engine._ability_on(src, StringName(str(cost_prompt["ability_id"]))) if src != null else null
	var cat = TableView._catalog()
	var opts: Array = []
	for cid in ch["candidates"]:
		if got.has(cid):
			continue
		var co: GameObject = engine.state.objects.get(int(cid))
		if co == null or not (co.definition is CardDefinition):
			continue
		var cd := co.definition as CardDefinition
		var detail := cd.type_line
		if engine.is_creature_now(co):
			detail += "  %d/%d" % [engine.power_of(co), engine.toughness_of(co)]
		if co.is_token:
			detail += "  (token)"
		opts.append({"value": int(cid), "label": cd.name, "detail": detail, "card": TableView._card_dict(engine, co, cat)})
	var left := int(ch["need"]) - got.size()
	var title := "Choose a card to %s" % str(ch["verb"]) if left == 1 else "Choose %d cards to %s (%d left)" % [int(ch["need"]), str(ch["verb"]), left]
	var sub := "To pay for %s: %s" % [src_name, engine._cost_text(ab) if ab != null else ""]
	return {"kind": "cost", "title": title, "sub": sub, "options": opts, "cancel": "Cancel", "faces": [],
		"sig": "cost:%d:%d:%d" % [int(cost_prompt["object_id"]), int(cost_prompt["at"]), got.size()]}


func _cancel_pending_cast() -> void:
	var c := GameAction.new()
	c.kind = GameAction.Kind.CANCEL_CAST
	c.player_id = you_seat
	submit(c)


func _pending_is_hostile() -> bool:
	var obj: GameObject = engine.state.objects.get(engine._cast_source)
	if obj == null or not (obj.definition is CardDefinition):
		return true
	var activating: bool = engine._act_ability_id != &""
	for a in (obj.definition as CardDefinition).abilities:
		var ab := a as Ability
		if ab == null:
			continue
		if activating and ab.ability_id != engine._act_ability_id:
			continue
		if not activating and ab.kind != &"SPELL":
			continue
		return TargetingManager.effects_hostile(ab.effects)
	return true


func _target_score(tid: int, me: int, hostile: bool) -> int:
	return TargetingManager.auto_score(engine, tid, me, hostile)


func activate_ability(object_id: int, ability_id: StringName, cost_picks: Dictionary = {}) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga.kind != GameAction.Kind.ACTIVATE_ABILITY or ga.object_id != object_id:
			continue
		if ga.ability_id != ability_id:
			continue
		## A person picks what a choosing cost takes (which creature to sacrifice, which card to discard) before it is paid.
		if cost_picks.is_empty() and _is_human(you_seat) and not all_bots:
			var cc: Array = engine.cost_choices(object_id, ability_id)
			if not cc.is_empty():
				cost_prompt = {"object_id": object_id, "ability_id": str(ability_id), "choices": cc, "at": 0, "picks": {}}
				prompt_seat = you_seat
				rebuild_view()
				var wait := SubmitResult.new()
				wait.ok = true
				return wait
		ga.extra["auto_pay"] = true
		if not cost_picks.is_empty():
			ga.extra["cost_picks"] = cost_picks
		var r: SubmitResult = submit(ga)
		if not r.ok:
			last_error = r.error
			rebuild_view()
			return r
		if engine.state.mode == EngineEnums.EngineMode.CASTING and _awaiting_id() == you_seat:
			## Targeted ability: pick the target for you (see _choose_target_auto).
			var picked: SubmitResult = _choose_target_auto(you_seat)
			if picked == null:
				var cancel_t := GameAction.new()
				cancel_t.kind = GameAction.Kind.CANCEL_CAST
				cancel_t.player_id = you_seat
				submit(cancel_t)
				r.ok = false
				r.error = "No legal target."
				last_error = r.error
				rebuild_view()
				return r
			r = picked
			if target_pending:
				rebuild_view()
				return r
			if not r.ok:
				last_error = r.error
				rebuild_view()
				return r
		if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
			if _awaiting_id() == you_seat:
				var cancel := GameAction.new()
				cancel.kind = GameAction.Kind.CANCEL_CAST
				cancel.player_id = you_seat
				submit(cancel)
				r.ok = false
				r.error = "Can't pay that."
				last_error = r.error
				rebuild_view()
				return r
		resolve_stack_then_yield()
		return r
	var missing := SubmitResult.new()
	missing.ok = false
	missing.error = _no_activation_reason(object_id)
	last_error = missing.error
	return missing


## Activates a mana ability by hand (one that automatic payment won't use, see card_menu): asks which cards pay a choosing cost
## first, like activate_ability. The mana goes to the pool.
func activate_mana_ability(object_id: int, ability_id: StringName, cost_picks: Dictionary = {}) -> SubmitResult:
	var r := SubmitResult.new()
	if not can_play():
		r.error = "Keep or mulligan first."
		last_error = r.error
		return r
	if cost_picks.is_empty() and _is_human(you_seat) and not all_bots:
		var cc: Array = engine.cost_choices(object_id, ability_id)
		if not cc.is_empty():
			cost_prompt = {"object_id": object_id, "ability_id": str(ability_id), "choices": cc, "at": 0, "picks": {}, "mana": true}
			prompt_seat = you_seat
			rebuild_view()
			r.ok = true
			return r
	var a := GameAction.new()
	a.kind = GameAction.Kind.ACTIVATE_MANA_ABILITY
	a.player_id = you_seat
	a.object_id = object_id
	a.ability_id = ability_id
	if not cost_picks.is_empty():
		a.extra = {"cost_picks": cost_picks}
	r = submit(a)
	if not r.ok:
		last_error = r.error
	rebuild_view()
	return r


func activate_auto(object_id: int) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	var matches: Array = []
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga.kind == GameAction.Kind.ACTIVATE_ABILITY and ga.object_id == object_id:
			matches.append(ga)
	if matches.size() > 1:
		var choose := SubmitResult.new()
		choose.ok = false
		choose.error = "Choose an ability."
		ability_menu_pending = object_id
		last_error = choose.error
		return choose
	if matches.size() == 1:
		return activate_ability(object_id, (matches[0] as GameAction).ability_id)
	var none := SubmitResult.new()
	none.ok = false
	none.error = _no_activation_reason(object_id)
	last_error = none.error
	return none


func _no_activation_reason(object_id: int) -> String:
	if engine == null:
		return "No activated ability."
	var report: Dictionary = engine.activation_report(object_id)
	var rows: Array = report.get("abilities", [])
	if rows.is_empty():
		return "No activated ability."
	var parts: PackedStringArray = PackedStringArray()
	for row in rows:
		if row is Dictionary:
			parts.append("%s: %s" % [str((row as Dictionary).get("cost", "")), str((row as Dictionary).get("reason", ""))])
	if parts.is_empty():
		return "No activated ability."
	return "\n".join(parts)


## Moves to the declare attackers step and lets you pick attackers (CR 508.1).
func begin_attack() -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if not can_play():
		r.error = "Keep or mulligan first."
		last_error = r.error
		return r
	if draw_waiting():
		r.error = "Draw your card first: click your deck."
		last_error = r.error
		rebuild_view()
		return r
	_advance_to_attackers()
	if engine.state.step != EngineEnums.Step.DECLARE_ATTACKERS or engine.state.active_player_id != you_seat:
		r.error = "Can't attack now."
		last_error = r.error
		rebuild_view()
		return r
	if engine.legal_attacker_ids(you_seat).is_empty():
		r.error = "No creature can attack right now (summoning sick, tapped, or defender)."
		last_error = r.error
		rebuild_view()
		return r
	choosing_attackers = true
	r.ok = true
	rebuild_view()
	return r


## Declares exactly these attackers (an empty array means no attack), then plays out combat.
func attack_with(ids: Array) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	_advance_to_attackers()
	if engine.state.step != EngineEnums.Step.DECLARE_ATTACKERS or engine.state.active_player_id != you_seat:
		var bad2 := SubmitResult.new()
		bad2.ok = false
		bad2.error = "Can't attack now."
		last_error = bad2.error
		choosing_attackers = false
		rebuild_view()
		return bad2
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_ATTACKERS
	a.player_id = you_seat
	a.extra = {attackers = ids}
	var r: SubmitResult = submit(a)
	if r.ok:
		choosing_attackers = false
		_pass_through_combat()
	rebuild_view()
	return r


## Every creature that can attack does. Used by LAN clients and quick play.
func attack_all() -> SubmitResult:
	if not can_play():
		return attack_with([])
	_advance_to_attackers()
	return attack_with(engine.legal_attacker_ids(you_seat))


func pass_once() -> void:
	if not can_play() or engine == null:
		return
	choosing_attackers = false
	if _awaiting_id() == you_seat:
		pass_priority(you_seat)
	var n := 0
	while n < 32 and engine != null and not engine.is_over():
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			rebuild_view()
			return
		if _awaiting_id() == you_seat:
			rebuild_view()
			return
		if not _ai_respond():
			return
	rebuild_view()


func resolve_stack_then_yield() -> void:
	if engine == null or not can_play():
		return
	var n := 0
	while n < 80 and engine != null and not engine.is_over():
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			rebuild_view()
			return
		if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
			if _awaiting_id() == you_seat:
				rebuild_view()
				return
			var cancel := GameAction.new()
			cancel.kind = GameAction.Kind.CANCEL_CAST
			cancel.player_id = _awaiting_id()
			submit(cancel)
			continue
		var empty := engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()
		var pid: int = _awaiting_id()
		if empty and pid == you_seat:
			rebuild_view()
			return
		if empty and pid == _other_seat() and engine.state.active_player_id == _other_seat():
			rebuild_view()
			return
		if pid == you_seat:
			pass_priority(you_seat)
			continue
		if not _ai_respond():
			return
	rebuild_view()


func _advance_to_attackers() -> void:
	var n := 0
	while n < 40 and engine != null and not engine.is_over():
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			rebuild_view()
			return
		if engine.state.active_player_id != you_seat:
			return
		if engine.state.step == EngineEnums.Step.DECLARE_ATTACKERS:
			return
		if _awaiting_id() == you_seat:
			pass_priority(you_seat)
		else:
			if not _ai_respond():
				return


func _pass_through_combat() -> void:
	var n := 0
	while n < 40 and engine != null and not engine.is_over():
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			rebuild_view()
			return
		if engine.state.active_player_id != you_seat:
			return
		if engine.state.phase != EngineEnums.Phase.COMBAT:
			return
		if _awaiting_id() == you_seat:
			pass_priority(you_seat)
		else:
			if not _ai_respond():
				return


## The seat across the table acts when it holds priority. Returns false when the game has to wait for a person:
## an online opponent who must declare blockers, or who has an instant-speed answer to what is on the stack.
func _ai_respond() -> bool:
	var pid: int = _awaiting_id()
	if pid != _other_seat():
		pass_priority(pid)
		return true
	if skip_ai:
		if blocks_needed(pid):
			blocks_seat = pid
			awaiting_blocks = pid == 0
			rebuild_view()
			return false
		if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
			var cancel_p := GameAction.new()
			cancel_p.kind = GameAction.Kind.CANCEL_CAST
			cancel_p.player_id = pid
			submit(cancel_p)
			return true
		var stack_busy := engine.state.stack != null and not (engine.state.stack as MagicStack).is_empty()
		if stack_busy and _can_respond(pid):
			rebuild_view()
			return false
		pass_priority(pid)
		return true
	if blocks_needed(pid):
		var blocks := GameAction.new()
		blocks.kind = GameAction.Kind.DECLARE_BLOCKERS
		blocks.player_id = pid
		blocks.extra = {blockers = AiBlocks.choose(engine, pid)}
		var br: SubmitResult = submit(blocks)
		if not br.ok:
			dbg("Bot block rejected: %s" % br.error)
			blocks.extra = {blockers = {}}
			submit(blocks)
		return true
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
		var cancel := GameAction.new()
		cancel.kind = GameAction.Kind.CANCEL_CAST
		cancel.player_id = pid
		submit(cancel)
		return true
	var empty := engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()
	if not empty:
		var legal: Array = engine.legal_actions(_other_seat())
		for act in legal:
			var ga := act as GameAction
			if ga.kind != GameAction.Kind.CAST_SPELL:
				continue
			var obj: GameObject = engine.state.objects.get(ga.object_id)
			var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
			var nm := def.name if def else ""
			if nm == "Counterspell" or nm == "Cancel":
				var cr: SubmitResult = cast_auto(_other_seat(), ga.object_id)
				if cr.ok:
					return true
		pass_priority(_other_seat())
		return true
	pass_priority(_other_seat())
	return true


## True when `pid` could cast a spell or use a non-mana ability right now (what a person would want to respond with).
func _can_respond(pid: int) -> bool:
	for act in engine.legal_actions(pid):
		var ga := act as GameAction
		if ga.kind == GameAction.Kind.CAST_SPELL or ga.kind == GameAction.Kind.ACTIVATE_ABILITY:
			return true
	return false


## You click your library: take the draw-step card (CR 504.1). Returns the card, or {} if there is nothing to take.
func ack_draw() -> Dictionary:
	if not draw_waiting():
		return {}
	var obj: GameObject = engine.take_turn_draw(you_seat)
	pending_draw_anim = false
	pending_draw_card = {}
	if obj == null:
		## A dredge question is open: the table shows it, and the draw is finished by the answer.
		if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
			dbg("Draw: dredge choice open")
			rebuild_view()
			return {}
		dbg("Draw from empty library")
		last_error = "Library is empty."
		rebuild_view()
		return {}
	## Nothing else happens in the draw step, so move on to Main 1 where cards can be played.
	## (Anything that does happen, like a trigger, still stops the loop in pass_once.)
	var stack_empty := engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()
	if engine.state.step == EngineEnums.Step.DRAW and _awaiting_id() == you_seat and stack_empty:
		pass_once()
	rebuild_view()
	var card: Dictionary = view.find_card(str(obj.object_id)) if view != null else {}
	dbg("Drew: %s" % str(card.get("name", "?")))
	dbg("Hand size: %d" % engine.hand_size(you_seat))
	dbg("Library remaining: %d" % engine.library_size(you_seat))
	return card


func draw_from_library(player_id: int = 0) -> Dictionary:
	if not can_play() or engine == null:
		return {}
	var obj: GameObject = engine.draw_card(player_id)
	if obj == null:
		dbg("Draw from empty library")
		last_error = "Library is empty."
		rebuild_view()
		return {}
	rebuild_view()
	var card: Dictionary = view.find_card(str(obj.object_id)) if view != null else {}
	var nm := str(card.get("name", "?"))
	dbg("Drew: %s" % nm)
	dbg("Hand size: %d" % engine.hand_size(player_id))
	dbg("Library remaining: %d" % engine.library_size(player_id))
	return card


func pass_priority(player_id: int) -> SubmitResult:
	var a := GameAction.new()
	a.kind = GameAction.Kind.PASS_PRIORITY
	a.player_id = player_id
	return submit(a)


func _awaiting_id() -> int:
	if engine == null or engine.state == null:
		return 0
	return int(engine.state.awaiting.get("player_id", 0))


func _stop_for_human_decision() -> bool:
	if engine == null or engine.state == null:
		return false
	if engine.state.mode != EngineEnums.EngineMode.AWAITING_DECISION:
		return false
	return _is_human(_awaiting_id())


func _ai_answer_decision() -> bool:
	var dec: PlayerDecision = engine.state.pending_decision as PlayerDecision
	var a := GameAction.new()
	a.player_id = _awaiting_id()
	if dec != null and dec.kind == &"OPTIONAL_YES_NO":
		a.kind = GameAction.Kind.SUBMIT_DECISION
		submit(a)
		return true
	if dec != null and not dec.candidates.is_empty():
		a.kind = GameAction.Kind.SUBMIT_DECISION
		a.extra = {choice = dec.candidates[0]}
		submit(a)
		return true
	a.kind = GameAction.Kind.DECLINE_DECISION
	submit(a)
	return true


func _resolve_choice_if_needed() -> bool:
	var st := engine.state
	if st.mode == EngineEnums.EngineMode.AWAITING_DECISION:
		if _is_human(_awaiting_id()):
			return false
		return _ai_answer_decision()
	if st.mode == EngineEnums.EngineMode.CHOOSING_REPLACEMENT:
		var a := GameAction.new()
		a.kind = GameAction.Kind.CHOOSE_REPLACEMENT
		a.player_id = _awaiting_id()
		a.extra = {dest_zone = EngineEnums.ZoneId.COMMAND}
		submit(a)
		return true
	if st.mode == EngineEnums.EngineMode.CHOOSING_SBA:
		var ids: Array = st.awaiting.get("object_ids", [])
		if not ids.is_empty():
			var a := GameAction.new()
			a.kind = GameAction.Kind.CHOOSE_SBA
			a.player_id = _awaiting_id()
			a.object_id = int(ids[0])
			submit(a)
			return true
	return false


func pass_until_active(player_id: int, max_steps: int = 80) -> void:
	_bulk += 1
	_pass_until_active_inner(player_id, max_steps)
	_bulk -= 1
	if _bulk == 0 and _view_dirty:
		rebuild_view()


func _pass_until_active_inner(player_id: int, max_steps: int) -> void:
	var n := 0
	while n < max_steps and engine != null and not engine.is_over():
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			return
		if engine.state.active_player_id == player_id:
			if engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2:
				if engine.state.stack == null or (engine.state.stack as MagicStack).is_empty():
					if engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY or _awaiting_id() != player_id:
						engine.priority.give(engine.state, player_id)
					return
		var pid := _awaiting_id()
		if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
			var cancel := GameAction.new()
			cancel.kind = GameAction.Kind.CANCEL_CAST
			cancel.player_id = pid
			submit(cancel)
			continue
		pass_priority(pid)


## Skip a cast that cannot do anything: a counter with an empty stack, or a
## creature-only spell with no creature on the battlefield. Uses effect kinds, not names.
static func ai_should_skip_cast(def: CardDefinition, stack_empty: bool, battlefield_has_creature: bool) -> bool:
	if def == null:
		return false
	if stack_empty and def.has_effect(&"COUNTER_SPELL"):
		return true
	if not battlefield_has_creature and def.spell_requires_creature_target():
		return true
	return false


## Rebuilds of the table view are skipped while a bot turn or a pass loop runs and done once when it ends: a rebuild costs up to a
## quarter of a second late in a game, and a turn used to make about sixty of them.
var _bulk: int = 0
var _view_dirty: bool = false


func ai_take_turn(player_id: int) -> void:
	_bulk += 1
	_ai_take_turn_inner(player_id)
	_bulk -= 1
	if _bulk == 0 and _view_dirty:
		rebuild_view()


func _ai_take_turn_inner(player_id: int) -> void:
	var n := 0
	var skip_cast: Dictionary = {}
	var declared_attack := false
	var used_abilities := {}
	while n < 48 and engine != null and not engine.is_over() and engine.state.active_player_id == player_id:
		n += 1
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			return
		var pid := _awaiting_id()
		if pid != player_id:
			if pid == you_seat and blocks_needed(you_seat):
				awaiting_blocks = true
				blocks_seat = you_seat
				rebuild_view()
				return
			pass_priority(pid)
			continue
		if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
			var cancel := GameAction.new()
			cancel.kind = GameAction.Kind.CANCEL_CAST
			cancel.player_id = pid
			submit(cancel)
			continue
		var t2 := Time.get_ticks_usec()
		var legal: Array = engine.legal_actions(player_id)
		_perf_add("bot legal_actions", t2)
		var lands: Array = []
		var spells: Array = []
		var attack: GameAction = null
		for act in legal:
			var ga := act as GameAction
			if ga.kind == GameAction.Kind.PLAY_LAND:
				lands.append(ga)
			elif ga.kind == GameAction.Kind.CAST_SPELL:
				if skip_cast.has(ga.object_id):
					continue
				var obj: GameObject = engine.state.objects.get(ga.object_id)
				var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
				var stack_empty := engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()
				if ai_should_skip_cast(def, stack_empty, _ai_has_creature_target(player_id)):
					continue
				spells.append(ga)
			elif ga.kind == GameAction.Kind.DECLARE_ATTACKERS and not declared_attack:
				attack = ga
		if not lands.is_empty():
			submit(_ai_best_land(player_id, lands))
			continue
		if not spells.is_empty():
			var spell := _ai_best_spell(player_id, spells)
			var cr := cast_auto(player_id, spell.object_id)
			if not cr.ok:
				skip_cast[spell.object_id] = true
			continue
		## Main phase, empty stack, nothing left to cast: equip, level up, make tokens and the like.
		if (engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2) and (engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()):
			var act_pick := _ai_pick_activation(player_id, legal, used_abilities)
			if act_pick != null:
				_ai_activate(player_id, act_pick, used_abilities)
				continue
		if attack != null:
			var foe := 1 if player_id == 0 else 0
			attack.extra = {attackers = AiBlocks.choose_attackers(engine, player_id, foe)}
			declared_attack = true
			submit(attack)
			continue
		pass_priority(player_id)
		if engine.state.active_player_id != player_id:
			return


func _ai_has_creature_target(_player_id: int) -> bool:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var obj: GameObject = engine.state.objects.get(oid)
		if obj != null and obj.definition is CardDefinition and (obj.definition as CardDefinition).is_creature():
			return true
	return false


func end_you_turn() -> void:
	if not can_play() or awaiting_blocks:
		return
	if draw_waiting():
		last_error = "Draw your card first: click your deck."
		rebuild_view()
		return
	choosing_attackers = false
	var other := 1 if you_seat == 0 else 0
	pass_until_active(other)
	if engine.is_over():
		return
	if skip_ai:
		return
	_finish_bot_turn(other)


## Runs the bot's turn to the end, unless it stops for your blockers.
func _finish_bot_turn(bot_id: int) -> void:
	ai_take_turn(bot_id)
	if awaiting_blocks or engine.is_over():
		return
	pass_until_active(you_seat)


## True when player_id is being attacked, hasn't declared blockers yet this combat,
## and has at least one creature that could legally block (CR 509.1).
func blocks_needed(player_id: int) -> bool:
	if engine == null or engine.state == null:
		return false
	if engine.state.step != EngineEnums.Step.DECLARE_BLOCKERS:
		return false
	if not (engine.state.combat is CombatState):
		return false
	var cs := engine.state.combat as CombatState
	if cs.blocks_declared:
		return false
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for aid in cs.attacker_ids:
		if engine.defender_of(int(aid)) != player_id:
			continue
		for oid in bf.object_ids:
			var obj: GameObject = engine.state.objects.get(oid)
			if obj != null and obj.controller_id == player_id and engine.can_block_attacker(obj.object_id, int(aid)):
				return true
	return false


## Your blockers while the bot attacks: {attacker_id: [blocker ids]}. Empty = no blocks.
## On success the bot's turn carries on.
func declare_blocks(blocks: Dictionary) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	if not awaiting_blocks and blocks_seat != you_seat:
		r.error = "Nothing to block right now."
		last_error = r.error
		return r
	var a := GameAction.new()
	a.kind = GameAction.Kind.DECLARE_BLOCKERS
	a.player_id = you_seat
	a.extra = {blockers = blocks}
	r = submit(a)
	if not r.ok:
		last_error = r.error
		rebuild_view()
		return r
	awaiting_blocks = false
	blocks_seat = -1
	if skip_ai:
		## Online: the attacker's combat carries on, played out from the attacker's seat.
		var attacker := engine.state.active_player_id
		as_seat(attacker, func() -> void: _pass_through_combat())
	else:
		_finish_bot_turn(1 if you_seat == 0 else 0)
	rebuild_view()
	return r



## The bot's land: one that makes the colors its commander needs, untapped before tapped.
func _ai_best_land(player_id: int, acts: Array) -> GameAction:
	var identity: Array = engine.commander_identity(player_id)
	var best: GameAction = acts[0]
	var best_score := -1
	for raw in acts:
		var ga := raw as GameAction
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
		if def == null:
			continue
		var score := 1
		var text := (def.type_line + " " + def.oracle_text).to_lower()
		for pair in [["W", "plains", "{w}"], ["U", "island", "{u}"], ["B", "swamp", "{b}"], ["R", "mountain", "{r}"], ["G", "forest", "{g}"]]:
			if identity.has(pair[0]) and (text.contains(str(pair[1])) or text.contains(str(pair[2]))):
				score += 10
		if text.contains("enters tapped") or text.contains("enters the battlefield tapped"):
			score -= 3
		if score > best_score:
			best_score = score
			best = ga
	return best


## The bot's spell: the commander as early as it can be cast, ramp early, then the most expensive thing it can afford (removal
## when the rival has something worth removing).
func _ai_best_spell(player_id: int, acts: Array) -> GameAction:
	var best: GameAction = acts[0]
	var best_score := -1
	var foe_has_creature := _ai_has_creature_target(player_id)
	var early := engine.state.turn_number <= 8
	for raw in acts:
		var ga := raw as GameAction
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
		if def == null:
			continue
		var score := 10 + def.cmc * 10
		var text := def.oracle_text.to_lower()
		if obj.zone == EngineEnums.ZoneId.COMMAND or obj.is_commander:
			score = 10000
		else:
			if def.is_creature():
				score += 5
			if early and (text.contains("search your library for a basic land") or (def.type_line.contains("Artifact") and text.contains("{t}: add"))):
				score += 60
			if foe_has_creature and (text.contains("destroy target") or text.contains("exile target") or text.contains("deals") and text.contains("damage to target")):
				score += 15
		if score > best_score:
			best_score = score
			best = ga
	return best


## "If ~ is in your opening hand, you may begin the game with it on the battlefield." (Leylines, Chancellors, Gemstone Caverns):
## a free "yes", so it simply happens when the hands are kept.
func _opening_hand_to_battlefield() -> void:
	for pid in engine.state.players.size():
		var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
		if hand == null:
			continue
		for oid in hand.object_ids.duplicate():
			var o: GameObject = engine.state.objects.get(oid)
			if o == null or not (o.definition is CardDefinition):
				continue
			if not (o.definition as CardDefinition).oracle_text.to_lower().contains("in your opening hand, you may begin the game with it on the battlefield"):
				continue
			engine.state.zones.move(int(oid), EngineEnums.ZoneId.BATTLEFIELD, pid)
			history.add_note("%s begins the game with %s on the battlefield." % [str(engine.state.players[pid].name), (o.definition as CardDefinition).name], "info")
	engine.process_zone_events()


## Abilities the bot will activate by itself: they only help it (draw, tokens, counters, equip ...), never lose a card or a loop.
const AI_SAFE_EFFECTS := ["DRAW", "CREATE_TOKEN", "SCRY", "SURVEIL", "GAIN_LIFE", "PUT_COUNTER", "ATTACH", "LOOK_TOP", "EXPLORE",
	"AMASS", "PROLIFERATE", "INCUBATE", "ADAPT", "BOLSTER", "FABRICATE", "CONNIVE", "MANIFEST", "POPULATE", "GET_ENERGY", "REORDER_TOP"]
const AI_BAD_COSTS := ["SACRIFICE_SELF", "SACRIFICE", "DISCARD", "PAY_LIFE", "REMOVE_COUNTER", "RETURN_OWN", "TAP_PERMANENTS",
	"UNTAP_PERMANENTS", "PAY_ENERGY", "ADD_COUNTER"]


## The next activated ability (equip, level up, a token maker ...) the bot should use this main phase, or null. Each ability is used
## once a turn (`used` remembers), which also keeps the bot from looping.
func _ai_pick_activation(player_id: int, legal: Array, used: Dictionary) -> GameAction:
	var best: GameAction = null
	var best_rank := -1
	for act in legal:
		var ga := act as GameAction
		if ga == null or ga.kind != GameAction.Kind.ACTIVATE_ABILITY:
			continue
		var key := "%d:%s" % [ga.object_id, str(ga.ability_id)]
		if used.has(key):
			continue
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		if obj == null or obj.controller_id != player_id:
			continue
		var ab: Ability = engine._ability_on(obj, ga.ability_id)
		if ab == null or ab.is_mana() or ab.effects.is_empty():
			continue
		var ok := true
		var rank := 1
		for c in ab.costs:
			var kind := str((c as AbilityCost).kind)
			if kind in AI_BAD_COSTS:
				ok = false
			elif kind == "LOYALTY":
				if int((c as AbilityCost).mana) < 0:
					ok = false
				rank = 3
			elif kind == "MANA" and "X" in str((c as AbilityCost).mana):
				ok = false
		for fx in ab.effects:
			var fk := str((fx as AbilityEffect).kind)
			if not fk in AI_SAFE_EFFECTS:
				ok = false
			## Counters go on its own side (a PUT_COUNTER on a target is picked automatically); an opposing -1/-1 isn't helped by this list.
			if fk == "PUT_COUNTER" and str((fx as AbilityEffect).params.get("name", "")) == "-1/-1":
				ok = false
			if fk == "ATTACH":
				rank = 4
			if fk == "DRAW" or fk == "CREATE_TOKEN":
				rank = maxi(rank, 2)
		if ok and rank > best_rank:
			best_rank = rank
			best = ga
	return best


func _ai_activate(player_id: int, ga: GameAction, used: Dictionary) -> void:
	used["%d:%s" % [ga.object_id, str(ga.ability_id)]] = true
	ga.extra["auto_pay"] = true
	var r := submit(ga)
	if not r.ok:
		return
	if engine.state.mode == EngineEnums.EngineMode.CASTING:
		if _choose_target_auto(player_id) == null:
			var cancel_t := GameAction.new()
			cancel_t.kind = GameAction.Kind.CANCEL_CAST
			cancel_t.player_id = player_id
			submit(cancel_t)
			return
	if engine.state.mode == EngineEnums.EngineMode.PAYING_COSTS or engine.state.mode == EngineEnums.EngineMode.CASTING:
		if _awaiting_id() == player_id:
			var cancel := GameAction.new()
			cancel.kind = GameAction.Kind.CANCEL_CAST
			cancel.player_id = player_id
			submit(cancel)
