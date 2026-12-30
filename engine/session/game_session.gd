class_name GameSession
extends RefCounted

const AiBlocks := preload("res://engine/session/ai_blocks.gd")
const AbilityCosts := preload("res://engine/costs/ability_costs.gd")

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
## The seat this table plays: its own, or that of a player its own player controls (`follow`; its own is then in own_seat).
var you_seat: int = 0
var own_seat: int = -1
## True while an online guest's action runs as that seat (see as_seat): the host's history is left alone then.
var _swapped := false
var _swap_home: int = 0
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
	return match_start == MatchStart.MAIN_GAME and (_swapped or _bulk > 0 or at_table(you_seat))


## Why not, for the person who clicked.
func why_not() -> String:
	return "Keep or Mulligan first." if match_start != MatchStart.MAIN_GAME or engine == null \
		else "%s controls you now and plays for you." % engine.state.players[engine.driver_of(you_seat)].name


# --- Controlling another player (CR 723, engine/turn/puppets.gd) ----------------------------------------------------------------------------

## The seat whose own player sits at this table.
func home() -> int:
	return own_seat if own_seat >= 0 else (_swap_home if _swapped else you_seat)


## This table's player decides for that seat.
func at_table(seat: int) -> bool:
	return engine == null or engine.state == null or engine.state.puppets.is_empty() or engine.driver_of(seat) == home()


## The seat a table plays now: of the players that are in its player's hands, the one who has something to decide.
func seat_for(table: int) -> int:
	if engine == null or engine.state == null or engine.state.puppets.is_empty() or engine.is_over():
		return table
	var mine: Array = range(engine.state.players.size()).filter(func(s: int) -> bool: return engine.driver_of(s) == table)
	if mine.is_empty():
		return table
	if mine.has(blocks_seat):
		return blocks_seat
	if (target_pending or not land_prompt.is_empty() or not cost_prompt.is_empty()) and mine.has(prompt_seat):
		return prompt_seat
	if mine.has(_awaiting_id()):
		return _awaiting_id()
	return engine.state.active_player_id if mine.has(engine.state.active_player_id) else int(mine[0])


## The table turns to the seat its player has to play now (asked whenever the table is drawn again).
func follow() -> void:
	var seat := seat_for(home())
	if seat == you_seat:
		return
	if own_seat < 0:
		own_seat = you_seat
	you_seat = seat
	if you_seat == own_seat:
		own_seat = -1
	choosing_attackers = false
	rebuild_view()


## The table as the online guest is to see it: turned to the seat the guest plays now.
func view_for_guest() -> TableView:
	var seat := 1 - seat_for(1)
	if engine == null or engine.state == null or seat == you_seat:
		return view
	var was := [you_seat, own_seat]
	own_seat = home()
	you_seat = seat
	var v := TableView.from_engine(engine, self)
	_stamp_unsupported(v)
	you_seat = was[0]
	own_seat = was[1]
	return v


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
	engine.restart_fn = _match_restarted
	_restarting = false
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
		## (what happens before the hands are kept isn't read from the log)
		history.add_note("Left out of the game (not found in the card database): %s." % ", ".join(demo.missing_cards), "info")
	for said in demo.companion_notes:
		history.add_note(said, "info")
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


## A card restarted the game (RulesEngine.restart_fn): new opening hands, and that player takes the first turn.
func _match_restarted(first: int) -> void:
	_restarting = true
	first_player = first
	kept = {0: false, 1: false}
	put_back_need.clear()
	put_back_remaining = 0
	selected_id = ""
	awaiting_blocks = false
	blocks_seat = -1
	target_prompt = {}
	target_pending = false
	land_prompt = {}
	cost_prompt = {}
	pending_draw_anim = false
	pending_draw_card = {}
	engine.manual_draw_seats = ([0, 1] if skip_ai else [home()]) if manual_draw else []
	if not _swapped:
		follow()
	history.add_note("%s restarts the game." % str(engine.state.players[first].name), "info")
	_deal_opening_hands()


var _restarting := false


## Nothing goes by itself any more: the game is over, or starts again.
func _stopped() -> bool:
	return engine == null or engine.is_over() or _restarting


## Seven cards each, then the keep-or-mulligan step.
func _deal_opening_hands() -> void:
	## (how big each starting deck was, the commander included)
	for p in engine.state.players:
		p.deck_began = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, p.player_id).object_ids.size() + engine.state.zones.get_zone(EngineEnums.ZoneId.COMMAND, p.player_id).object_ids.size()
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
		if _powder_hand(seat):
			continue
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
	if not _swapped:
		_swap_home = home()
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
	if skip_ai or all_bots:
		return skip_ai
	return pid == you_seat if engine == null else engine.driver_of(pid) == home()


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
		history.pump(engine, home(), match_start == MatchStart.MAIN_GAME)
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


## "Any time you could mulligan and ~ is in your hand, you may exile all the cards from your hand, then draw that many cards." (Serum Powder)
static func is_powder(card: GameObject) -> bool:
	return card != null and card.definition is CardDefinition and bool(KeywordRules.static_of(card.definition, "powder", false))


## Uses one if there is one in that hand (it isn't a mulligan, so it doesn't count as one). True when it happened.
func use_powder(player_id: int) -> bool:
	if (match_start != MatchStart.MULLIGAN_DECISION and not (skip_ai and match_start == MatchStart.PUT_BACK)) or bool(kept.get(player_id, false)) \
			or int(put_back_need.get(player_id, 0)) > 0 or player_id < 0 or player_id >= engine.state.players.size():
		return false
	if not _powder_hand(player_id):
		return false
	rebuild_view()
	return true


func _powder_hand(seat: int) -> bool:
	var ids: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, seat).object_ids.duplicate()
	if not ids.any(func(id: Variant) -> bool: return is_powder(engine.state.objects.get(id))):
		return false
	for id in ids:
		engine.state.zones.move(int(id), EngineEnums.ZoneId.EXILE, seat)
	engine.draw_n(seat, ids.size())
	history.add_note("%s uses Serum Powder: %d cards exiled, %d new ones." % [str(engine.state.players[seat].name), ids.size(), ids.size()], "info")
	return true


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
		var again := _restarting
		_restarting = false
		_opening_hand_to_battlefield()
		AbilityExecutor.Gannet.begin(engine)
		dbg("GAME_READY. Hand %d, library %d" % [engine.hand_size(0), engine.library_size(0)])
		## The rival won the flip: it plays its first turn before you get yours.
		if first_player != you_seat and not skip_ai and engine.state.active_player_id == first_player:
			if not again:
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
			"cancel": cancel, "faces": faces, "sig": "decision:%d:%s:%s" % [dec.decision_id, dec.link, dec.prompt], "any_name": dec.any_name, "name_filter": dec.name_filter}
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
				var ar := submit(a)
				if ar.ok:
					resolve_stack_then_yield()
				else:
					last_error = ar.error
	)


func prompt_text() -> String:
	if engine == null or engine.state == null:
		return ""
	if engine.is_over():
		if engine.state.winners.is_empty():
			return "The game is a draw."
		if engine.state.winners.has(you_seat):
			return "You won."
		return "You lost."
	if not can_play():
		return why_not()
	if you_seat != home() and engine.state.mode != EngineEnums.EngineMode.AWAITING_DECISION and not awaiting_blocks and not choosing_attackers:
		return "You control %s: you're playing for them, with their cards." % engine.state.players[you_seat].name
	if choosing_attackers:
		return "Declare attackers — double-click each creature to send in (summoning-sick ones can't attack), then right-click one and choose Attack, or press Attack."
	if awaiting_blocks and engine.block_boss() == you_seat and engine.blocks_defender() != you_seat:
		return "You choose how %s's creatures block — click one of them, then the attacker it should block. Confirm blocks when done." % engine.state.players[engine.blocks_defender()].name
	if awaiting_blocks:
		return "Blocking — click one of your creatures, then the attacker it should block. Confirm blocks when done."
	if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
		if engine.state.pending_decision is PlayerDecision:
			var asked := (engine.state.pending_decision as PlayerDecision).prompt
			if asked != "":
				return asked
		return "A choice is waiting."
	if not _waiting_entries().is_empty():
		if _awaiting_id() == you_seat:
			return "%s is about to happen. Press the green button to go on." % _waiting_name()
		return "Waiting on the opponent."
	if engine.state.draw_pending and engine.state.active_player_id == you_seat:
		return "Click your deck (bottom right) to draw your card."
	if engine.state.step == EngineEnums.Step.DECLARE_ATTACKERS and engine.state.active_player_id == you_seat:
		var n: int = engine.legal_attacker_ids(you_seat).size()
		if n > 0:
			return "Combat: attack with up to %d creature(s), or press the green button to skip." % n
		return "Combat: none of your creatures can attack. Press the green button."
	if engine.state.active_player_id == you_seat and (
		engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2
	):
		return "Your turn: play cards with a gold border, or press End turn."
	if engine.state.active_player_id != you_seat:
		return "The rival's turn."
	return "Press the green button to go on."


## `face` "back": the back face of a modal double-faced card is the land that is played.
## (a land with a price to enter, like Lotus Vale: which lands are sacrificed is asked in the cost prompt)
func _ask_land_toll(object_id: int, face: String, etb_choice: int) -> bool:
	var land: GameObject = engine.state.objects.get(object_id)
	var toll := ZoneManager.toll_of(land) if face != "back" else {}
	if toll.is_empty():
		return false
	var pool: Array = engine.state.zones.toll_pool(land, toll, you_seat).map(func(o: GameObject) -> int: return o.object_id)
	if pool.size() <= int(toll["n"]):
		return false
	cost_prompt = {"object_id": object_id, "ability_id": "", "at": 0, "picks": {}, "land": {"face": face, "etb": etb_choice},
		"choices": [{"index": "toll", "need": int(toll["n"]), "candidates": pool, "verb": str(toll["act"]).to_lower()}]}
	prompt_seat = you_seat
	rebuild_view()
	return true


func play_land(object_id: int, etb_choice: int = -1, face: String = "", toll_picks: Array = []) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	## Lands with "you may reveal a card / pay N life, otherwise it enters tapped": ask first.
	if etb_choice < 0:
		var q := _land_question(object_id, face)
		if not q.is_empty():
			q["face"] = face
			land_prompt = q
			prompt_seat = you_seat
			var wait := SubmitResult.new()
			wait.ok = true
			target_pending = true
			return wait
	if toll_picks.is_empty() and _ask_land_toll(object_id, face, etb_choice):
		var pick_first := SubmitResult.new()
		pick_first.ok = true
		return pick_first
	var a := GameAction.new()
	a.kind = GameAction.Kind.PLAY_LAND
	a.player_id = you_seat
	a.object_id = object_id
	if face != "":
		a.extra = {"face": face}
	if not toll_picks.is_empty():
		a.extra["toll_picks"] = toll_picks
	engine.state.zones.etb_choice = etb_choice
	var r: SubmitResult = submit(a)
	engine.state.zones.etb_choice = -1
	if r.ok:
		resolve_stack_then_yield()
	return r


func _land_question(object_id: int, face: String = "") -> Dictionary:
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null or not (obj.definition is CardDefinition):
		return {}
	var def := obj.definition as CardDefinition
	if face == "back" and def.back_face != null:
		def = def.back_face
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
	return play_land(int(q.get("object_id", 0)), 1 if accept else 0, str(q.get("face", "")))


func cast_auto(player_id: int, object_id: int, extra: Dictionary = {}) -> SubmitResult:
	if not can_play():
		var bad := SubmitResult.new()
		bad.ok = false
		bad.error = "Keep or mulligan first."
		last_error = bad.error
		return bad
	## A person picks what the spell's own costs take (which creature to sacrifice, which card to discard) before it is cast.
	if _is_human(player_id) and not all_bots and not extra.has("cost_picks") and _ask_cast_costs(player_id, object_id, extra):
		var wait := SubmitResult.new()
		wait.ok = true
		return wait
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


## Opens the cost prompt for a spell whose costs leave a choice (KeywordRules.choose_for). False when there is nothing to ask, or the
## spell can't be cast anyway (the cast itself then says why).
func _ask_cast_costs(player_id: int, object_id: int, extra: Dictionary) -> bool:
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null or not (obj.definition is CardDefinition):
		return false
	var turned: bool = engine.show_as(obj, extra)
	var pl: Dictionary = engine.kw.plan(player_id, obj, extra)
	var cc: Array = pl.get("choosing", [])
	var asks: bool = bool(pl.ok) and not cc.is_empty() and not engine._missing_required_target(obj) \
			and engine.kw.timing_ok(player_id, obj, str(extra.get("mode", ""))) and engine.kw.afford(player_id, obj, pl.cost, pl.get("tap_ids", []))
	if turned:
		engine.show_front(obj)
	if not asks:
		return false
	cost_prompt = {"object_id": object_id, "ability_id": "", "choices": cc, "at": 0, "picks": {}, "cast": extra.duplicate(true)}
	prompt_seat = player_id
	rebuild_view()
	return true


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
	## (which faces of a modal double-faced card can be cast, "" being the front, and which can be played as a land)
	var castable_now := {}
	var land_faces: Array = []
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga == null or ga.object_id != object_id:
			continue
		if ga.kind == GameAction.Kind.CAST_SPELL:
			castable_now[KeywordRules.side_of(ga.extra)] = true
		elif ga.kind == GameAction.Kind.PLAY_LAND:
			land_faces.append(str(ga.extra.get("face", "")))
	if not castable_now.is_empty():
		for o in engine.kw.affordable_options(you_seat, obj):
			var od: Dictionary = o
			if castable_now.has(KeywordRules.side_of(od.extra)):
				out.append({"label": str(od.label), "detail": str(od.detail), "kind": "cast", "extra": od.extra})
	var whole := obj.definition as CardDefinition if obj.definition is CardDefinition else null
	if whole != null and whole.modal_dfc and obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		for lf in land_faces:
			out.append(_land_face_entry(whole, str(lf), object_id))
	elif whole != null and not land_faces.is_empty() and (obj.zone in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.GRAVEYARD] or (obj.zone == EngineEnums.ZoneId.HAND and obj.owner_id != you_seat)):
		out.append({"label": "Play %s as your land" % whole.name, "detail": "Play it from this pile as your land drop", "kind": "land", "object_id": object_id})
	## A prepared creature lists its spell: the copy waiting in exile (CR 722.3c).
	out.append_array(_prepared_entries(obj))
	for act2 in engine.kw.special_actions(you_seat):
		var sa := act2 as GameAction
		if sa != null and sa.object_id == object_id:
			out.append({"label": str(sa.extra.get("label", "Action")), "detail": str(sa.extra.get("detail", "")), "kind": "special", "action": sa})
	if obj.zone == EngineEnums.ZoneId.BATTLEFIELD and obj.controller_id == you_seat:
		out.append_array(_ability_entries(obj))
	elif obj.zone == EngineEnums.ZoneId.HAND and obj.owner_id == you_seat:
		## Abilities that work from the hand ("{2}{W}, Discard ~: ...", channel, forecast).
		for he in _ability_entries(obj):
			var hab: Ability = engine._ability_on(obj, StringName(str((he as Dictionary).get("ability_id", ""))))
			if hab != null and hab.restrictions.has("FROM_HAND"):
				out.append(he)
	elif obj.zone in [EngineEnums.ZoneId.COMMAND, EngineEnums.ZoneId.EXILE] and obj.owner_id == you_seat:
		## ("{1}{G}{W}{U}: Put ~ onto the battlefield from the command zone.")
		for fe in _ability_entries(obj):
			var fab: Ability = engine._ability_on(obj, StringName(str((fe as Dictionary).get("ability_id", ""))))
			if fab != null and RulesEngine.works_in(fab, obj.zone):
				out.append(fe)
	elif obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
		## "Any player may activate this ability." on another player's permanent (CR 602.2).
		for e in _ability_entries(obj):
			var ab: Ability = engine._ability_on(obj, StringName(str((e as Dictionary).get("ability_id", ""))))
			if ab != null and ab.restrictions.has("ANY_PLAYER"):
				out.append(e)
	return out


## "Play <face> as your land" for a modal double-faced card.
func _land_face_entry(whole: CardDefinition, face: String, object_id: int) -> Dictionary:
	var shown := whole.back_face if face == "back" else whole
	return {"label": "Play %s as your land" % shown.name, "detail": shown.oracle_text, "kind": "land", "extra": {"face": face} if face != "" else {}, "object_id": object_id}


## "Cast <spell>" for a prepared creature you control, from the copy in exile; greyed out with the reason when it can't be cast now.
func _prepared_entries(obj: GameObject) -> Array:
	var copy: GameObject = engine.state.objects.get(int(obj.marks.get("prepared_copy", 0))) if obj.zone == EngineEnums.ZoneId.BATTLEFIELD else null
	if copy == null or not (copy.definition is CardDefinition) or not engine.can_play_from_exile(you_seat, copy):
		return []
	var cd := copy.definition as CardDefinition
	var label := "Cast %s %s" % [cd.name, cd.mana_cost]
	var castable := false
	for act in engine.legal_actions(you_seat):
		var ga := act as GameAction
		if ga != null and ga.kind == GameAction.Kind.CAST_SPELL and ga.object_id == copy.object_id:
			castable = true
	var opts: Array = engine.kw.affordable_options(you_seat, copy) if castable else []
	var out: Array = []
	for o in opts:
		var od: Dictionary = o
		out.append({"label": label, "detail": "%s  (it's no longer prepared after that)" % cd.oracle_text, "kind": "cast", "extra": od.extra, "object_id": copy.object_id})
	if out.is_empty():
		var why := "You can't pay for it right now"
		if not castable:
			why = "Only in your main phase, with nothing on the stack" if not cd.is_instant() and not engine.kw.timing_ok(you_seat, copy, "") else "It can't be cast right now (no legal target, or it isn't your priority)"
		out.append({"label": label, "detail": why, "kind": "cast", "extra": {}, "object_id": copy.object_id, "disabled": true})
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
		## (the spell of a prepared creature marks the creature)
		if ga.kind == GameAction.Kind.CAST_SPELL:
			var cp: GameObject = engine.state.objects.get(ga.object_id)
			if cp != null and cp.marks.has("prepared_by") and not engine.kw.affordable_options(you_seat, cp).is_empty():
				out[str(int(cp.marks["prepared_by"]))] = true
			continue
		var manual_mana := ga.kind == GameAction.Kind.ACTIVATE_MANA_ABILITY
		if ga.kind != GameAction.Kind.ACTIVATE_ABILITY and not manual_mana:
			continue
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		var ab: Ability = engine._ability_on(obj, ga.ability_id) if obj != null else null
		if ab == null or (manual_mana and not engine._consumes_cards(ga.object_id, ga.ability_id) and not engine.mana_does_more(ab)):
			continue
		var mc := engine.ability_mana(obj, ab)
		if mc.is_zero() or engine.can_afford_ability(you_seat, obj, ab, mc):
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
	"POWERED_UP": "Power-up: it was already used",
	"EXHAUSTED": "Exhaust: it was already used",
	"ONLY_ONCE": "It can be used only once, and it was",
	"NO_MORE_THIS_TURN": "It was used as often as it can be this turn",
	"NOT_MAX_SPEED": "Only at max speed",
	"NOT_YOUR_PRIORITY": "Wait until it's your priority",
	"NOT_CONTROLLER": "You don't control it",
	"FROM_HAND": "Activated from your hand, not the battlefield",
	"NOT_IN_EXILE": "Works only while this card is in exile", "NOT_IN_COMMAND_ZONE": "Works only while this card is in the command zone",
	"NOT_IN_GRAVEYARD": "Works only while the card is in your graveyard",
	"NOT_FORECAST_TIME": "Only during your upkeep, once each turn",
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
		var manual_mana := ab.is_mana() and (engine._consumes_cards(obj.object_id, ab.ability_id) or engine.mana_does_more(ab))
		if not ab.is_activated() and not manual_mana:
			continue
		var label := ab.text if ab.text != "" else "%s: %s" % [engine._cost_text(ab), "Add mana" if manual_mana else "Activate"]
		var entry := {"label": label, "kind": "mana" if manual_mana else "ability", "ability_id": str(ab.ability_id)}
		var why := ""
		if not legal.has(str(ab.ability_id)):
			var code: String = engine._activation_reason(obj, ab)
			why = str(ACTIVATION_WORDS.get(code, "Can't be activated right now (%s)" % code.to_lower().replace("_", " ")))
		else:
			var mc := engine.ability_mana(obj, ab)
			if not mc.is_zero() and not engine.can_afford_ability(you_seat, obj, ab, mc):
				why = "Not enough mana: it costs %s" % mc.to_text()
		if why != "":
			entry["kind"] = "unavailable"
			entry["disabled"] = true
			entry["detail"] = why
		else:
			entry["detail"] = _ability_facts(obj, ab)
		## "{T}: A player of your choice adds {C}.": one entry for each player
		if manual_mana and why == "" and ab.effects.any(func(fx: AbilityEffect) -> bool: return str(fx.params.get("who", "")) == "MANA_SEAT"):
			for seat in engine.state.players:
				if not seat.lost:
					out.append(entry.merged({"label": "%s (%s)" % [label, "you" if seat.player_id == you_seat else seat.name], "mana_seat": seat.player_id}, true))
			continue
		out.append(entry)
	return out


## "Cost: {2}, {T} · choose 1 target · uses the stack" for a usable ability.
func _ability_facts(obj: GameObject, ab: Ability) -> String:
	var parts := PackedStringArray()
	var cost: String = engine._cost_text(ab)
	if cost != "":
		parts.append("Cost: " + cost)
	for cc in engine.cost_choices(obj.object_id, ab.ability_id, 0, you_seat):
		parts.append("you choose what to %s" % str((cc as Dictionary).get("verb", "use")))
	if ab.targets.any(func(t: Variant) -> bool: return t is Dictionary and (t as Dictionary).has("times")):
		parts.append("choose targets")
	elif ab.targets.any(func(t: Variant) -> bool: return not (t as Dictionary).has("chosen")):
		var aims := ab.targets.filter(func(t: Variant) -> bool: return not (t as Dictionary).has("chosen")).size()
		parts.append("choose %d target%s" % [aims, "" if aims == 1 else "s"])
	parts.append("mana ability: no stack" if ab.is_mana() else "uses the stack (players can respond)")
	return " · ".join(parts)


## Runs one entry from card_menu().
func run_card_entry(object_id: int, entry: Dictionary) -> SubmitResult:
	## (an entry about another object: a prepared creature's spell in exile, a card in a pile)
	object_id = int(entry.get("object_id", object_id))
	if bool(entry.get("disabled", false)):
		var no := SubmitResult.new()
		no.ok = false
		no.error = str(entry.get("detail", ""))
		last_error = no.error
		return no
	match str(entry.get("kind", "")):
		"cast":
			return cast_auto(you_seat, object_id, entry.get("extra", {}))
		"land":
			return play_land(object_id, -1, str((entry.get("extra", {}) as Dictionary).get("face", "")))
		"special":
			var r: SubmitResult = submit(entry.action as GameAction)
			if r.ok:
				resolve_stack_then_yield()
			return r
		"ability":
			return activate_ability(object_id, StringName(str(entry.get("ability_id", ""))))
		"mana":
			return activate_mana_ability(object_id, StringName(str(entry.get("ability_id", ""))), {}, int(entry.get("mana_seat", -1)))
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
			land_plays[ga.object_id] = land_plays.get(ga.object_id, []) + [str(ga.extra.get("face", ""))]
	var pile: Array = z.object_ids
	## (also the other player's cards you may play from there)
	if zone_id in [EngineEnums.ZoneId.EXILE, EngineEnums.ZoneId.GRAVEYARD]:
		pile = AbilityExecutor.PlayEffects.in_reach(engine, you_seat, zone_id)
	elif zone_id == EngineEnums.ZoneId.LIBRARY:
		pile = pile + engine.tops_lent(you_seat)
	for oid in pile:
		var obj: GameObject = engine.state.objects.get(oid)
		var d: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
		if legal.has(oid):
			for o in engine.kw.affordable_options(you_seat, obj):
				var od: Dictionary = o
				out.append({"label": "%s — %s" % [d.name if d != null else "Card", str(od.label)], "detail": str(od.detail), "kind": "cast", "extra": od.extra, "object_id": oid})
		## A land that may be played from here (for example one exiled with "you may play it this turn").
		if land_plays.has(oid) and d != null and d.modal_dfc:
			for lf in land_plays[oid]:
				out.append(_land_face_entry(d, str(lf), oid))
		elif land_plays.has(oid):
			out.append({"label": "%s — Play land" % (d.name if d != null else "Land"), "detail": "Play it from this pile as your land drop", "kind": "land", "object_id": oid})
		## Special actions from this zone: encore, eternalize, embalm, unearth, scavenge, plot casts ...
		for act in engine.kw.special_actions(you_seat):
			var sa := act as GameAction
			if sa != null and sa.object_id == oid:
				out.append({"label": "%s — %s" % [d.name if d != null else "Card", str(sa.extra.get("label", "Action"))], "detail": str(sa.extra.get("detail", "")), "kind": "special", "action": sa, "object_id": oid})
		## Abilities that work from the graveyard ("{2}, Exile ~ from your graveyard: Draw a card.", CR 113.6k).
		if obj != null and zone_id in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.EXILE] and obj.owner_id == you_seat and not obj.face_down:
			for a in engine._active_abilities(obj):
				var gab := a as Ability
				if gab == null or not (gab.is_activated() or gab.is_mana()) or not RulesEngine.works_in(gab, zone_id):
					continue
				var gentry := {"label": "%s — %s" % [d.name if d != null else "Card", gab.text if gab.text != "" else "Activate"], "kind": "mana" if gab.is_mana() else "ability",
					"ability_id": str(gab.ability_id), "object_id": oid}
				var gwhy: String = engine._activation_reason(obj, gab)
				var gmc := engine.ability_mana(obj, gab)
				if gwhy != "LEGAL":
					gentry["kind"] = "unavailable"
					gentry["disabled"] = true
					gentry["detail"] = str(ACTIVATION_WORDS.get(gwhy, "Can't be activated right now (%s)" % gwhy.to_lower().replace("_", " ")))
				elif not gmc.is_zero() and not engine.can_afford_ability(you_seat, engine.state.objects.get(oid), gab, gmc):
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
	while engine.state.mode == EngineEnums.EngineMode.CASTING and guard < 60:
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
			if ga == null or ga.kind != GameAction.Kind.CHOOSE_TARGETS or ga.targets.is_empty() or int(ga.targets[0]) == TargetingManager.NO_TARGET:
				continue
			cand_ids.append(int(ga.targets[0]))
			var sc := _target_score(int(ga.targets[0]), player_id, slot_hostile)
			if sc > best_score:
				best_score = sc
				best = ga
		if best == null:
			return null
		## You choose your own targets; with a single legal one there is nothing to choose.
		## (an "up to" slot is always a choice: you may leave it empty)
		var optional := bool(slot_dict.get("optional", false))
		if player_id == you_seat and not all_bots and (cand_ids.size() > 1 or optional):
			_open_target_prompt(cand_ids, slot, slot_hostile, slot_dict)
			var wait := SubmitResult.new()
			wait.ok = true
			return wait
		## The bot leaves an "up to" slot empty rather than hit its own side (or help yours).
		if optional and best_score < 0:
			best.targets = [TargetingManager.NO_TARGET]
		best.extra = {auto_pay = true}
		last = submit(best)
		if last == null or not last.ok:
			return last
	return last


func _open_target_prompt(cand_ids: Array, slot: int, hostile: bool, slot_dict: Dictionary = {}) -> void:
	var src: GameObject = engine.state.objects.get(engine._cast_source)
	var src_name := (src.definition as CardDefinition).name if src != null and src.definition is CardDefinition else "the ability"
	var options: Array = []
	cand_ids.sort_custom(func(a, b) -> bool: return _target_score(int(a), you_seat, hostile) > _target_score(int(b), you_seat, hostile))
	for tid in cand_ids:
		options.append(_target_option(int(tid)))
	## "Up to two target creatures": you can stop here, with fewer or none at all.
	if bool(slot_dict.get("optional", false)):
		var have := 0
		for t in engine._cast_targets:
			if int(t) != TargetingManager.NO_TARGET:
				have += 1
		options.append({"id": TargetingManager.NO_TARGET, "label": "No more targets" if have > 0 else "No target", "detail": "Go on with %d" % have if have > 0 else "Go on without one",
			"kind": "none", "mine": true})
	var total: int = engine._cast_queries.size()
	## What the spell does, so it is clear whether the pick is for damage, healing, a counter ...
	var what := ""
	if src != null and src.definition is CardDefinition:
		what = (src.definition as CardDefinition).oracle_text.replace((src.definition as CardDefinition).name, "~")
		what = what.replace("~", src_name)
		if what.length() > 240:
			what = what.substr(0, 237) + "..."
	var steps := "Target %d of %d" % [slot + 1, total] if total > 1 else ""
	if bool(slot_dict.get("any_number", false)):
		steps = "Target %d (any number)" % (slot + 1)
	elif bool(slot_dict.get("optional", false)) and total > 1:
		steps = "Target %d (up to %d)" % [slot + 1, total]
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
	## (a click on the creature itself means its counter, when it has only one kind to give)
	if not (ch["candidates"] as Array).has(card_id):
		var on_it: Array = (ch.get("options", []) as Array).filter(func(o: Dictionary) -> bool: return int(o.get("object_id", 0)) == card_id)
		if on_it.size() == 1:
			card_id = int((on_it[0] as Dictionary)["value"])
	if not (ch["candidates"] as Array).has(card_id):
		wait.ok = false
		wait.error = "That can't pay this cost."
		last_error = wait.error
		return wait
	var picks: Dictionary = cost_prompt["picks"]
	var got: Array = picks.get(str(ch["index"]), [])
	if ch.has("mv_sum") and not AbilityCosts.adds_up(engine, got, ch["candidates"], int(ch["mv_sum"])).has(card_id):
		wait.ok = false
		wait.error = "With that one the mana values can't add up to %d." % int(ch["mv_sum"])
		last_error = wait.error
		return wait
	## (counters can come off the same permanent more than once)
	if got.count(card_id) < int((ch.get("caps", {}) as Dictionary).get(card_id, 1)):
		got.append(card_id)
	picks[str(ch["index"])] = got
	if (int(ch["need"]) >= 0 and got.size() < int(ch["need"])) or (ch.has("mv_sum") and AbilityCosts._total(engine, got) < int(ch["mv_sum"])) \
			or (int(ch["need"]) < 0 and not ch.has("mv_sum") and AbilityCosts._power(engine, got, str(ch.get("pips", ""))) < int(ch["power"])):
		rebuild_view()
		return wait
	## (how much is paid for depends on the number just named)
	if str(ch.get("kind", "")) == "X":
		choices.append_array(engine.cost_choices(int(cost_prompt["object_id"]), StringName(str(cost_prompt["ability_id"])), card_id, you_seat))
	cost_prompt["at"] = int(cost_prompt["at"]) + 1
	if int(cost_prompt["at"]) < choices.size():
		rebuild_view()
		return wait
	var oid := int(cost_prompt["object_id"])
	var aid := StringName(str(cost_prompt["ability_id"]))
	var for_mana := bool(cost_prompt.get("mana", false))
	if cost_prompt.has("cast"):
		var ex: Dictionary = cost_prompt["cast"]
		ex["cost_picks"] = picks
		cost_prompt = {}
		return cast_auto(you_seat, oid, ex)
	if cost_prompt.has("land"):
		var land: Dictionary = cost_prompt["land"]
		cost_prompt = {}
		return play_land(oid, int(land["etb"]), str(land["face"]), picks["toll"])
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
	for op in ch.get("options", []):
		var left_there := int((ch["caps"] as Dictionary).get(op["value"], 1)) - got.count(op["value"])
		var holder: GameObject = engine.state.objects.get(int(op["object_id"]))
		if left_there > 0 and holder != null:
			opts.append({"value": int(op["value"]), "label": str(op["label"]), "detail": "%d left on it" % left_there, "card": TableView._card_dict(engine, holder, cat)})
	for cid in ch["candidates"]:
		if got.has(cid) or str(ch.get("kind", "")) in ["X", "COLOR"] or ch.has("options"):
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
	if ch.has("options"):
		title = "Choose %s to remove (%d left)" % ["a counter" if int(ch["need"]) == 1 else "%d counters" % int(ch["need"]), left]
	if ch.has("mv_sum"):
		var fits := AbilityCosts.adds_up(engine, got, ch["candidates"], int(ch["mv_sum"]))
		opts = opts.filter(func(o: Dictionary) -> bool: return fits.has(int(o["value"])))
		title = "Choose what to %s: total mana value %d (%d so far)" % [str(ch["verb"]), int(ch["mv_sum"]), AbilityCosts._total(engine, got)]
	elif ch.has("pips"):
		title = "Choose cards to exile with %d such mana symbols among their costs (%d so far)" % [int(ch["power"]), AbilityCosts._power(engine, got, str(ch["pips"]))]
	elif int(ch["need"]) < 0:
		title = "Tap creatures with total power %d (%d so far)" % [int(ch["power"]), AbilityCosts._power(engine, got)]
	if str(ch.get("kind", "")) == "X":
		title = str(ch.get("title", "How much is X?"))
		var bare := title.begins_with("How many")
		for xn in ch["candidates"]:
			opts.append({"value": int(xn), "label": str(int(xn)) if bare else "X = %d" % int(xn), "detail": "The most you can pay for" if xn == ch["candidates"][0] else ""})
	if str(ch.get("kind", "")) == "COLOR":
		title = str(ch["title"])
		for hn in ch["candidates"]:
			opts.append({"value": int(hn), "label": ["White", "Blue", "Black", "Red", "Green", "Colorless"][int(hn)], "detail": "{%s}" % MANA_COLORS[int(hn)]})
	if cost_prompt.has("cast") or cost_prompt.has("land"):
		return {"kind": "cost", "title": title, "sub": "To %s %s" % ["cast" if cost_prompt.has("cast") else "play", src_name], "options": opts, "cancel": "Cancel", "faces": [],
			"sig": "cost:%d:%d:%d" % [int(cost_prompt["object_id"]), int(cost_prompt["at"]), got.size()]}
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


## The question "How much is X?" for an activated ability with {X} in its cost, or one that costs "any number of" something (CR 602.2b),
## as a cost choice; [] without one.
func _x_choice(object_id: int, ability_id: StringName) -> Array:
	var obj: GameObject = engine.state.objects.get(object_id)
	var ab: Ability = engine._ability_on(obj, ability_id) if obj != null else null
	var numbers: Array = engine.x_choices_of_ability(you_seat, obj, ab) if ab != null else []
	if numbers.is_empty():
		return []
	return [{"index": "x", "kind": "X", "need": 1, "candidates": numbers, "verb": "choose X", "title": AbilityCosts.number_title(ab)}]


## Everything a person is asked before an ability is paid for: the number first (what else is asked depends on it), then the cards.
func _cost_questions(object_id: int, ability_id: StringName) -> Array:
	var x := _x_choice(object_id, ability_id)
	return x if not x.is_empty() else engine.cost_choices(object_id, ability_id, 0, you_seat)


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
			var cc: Array = _cost_questions(object_id, ability_id)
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
			if cost_picks.has("x"):
				ga.extra["x"] = int((cost_picks["x"] as Array)[0])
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


const MANA_COLORS := ["W", "U", "B", "R", "G", "C"]


## Activates a mana ability by hand (one that automatic payment won't use, see card_menu): asks which cards pay a choosing cost
## first, like activate_ability. The mana goes to the pool.
func activate_mana_ability(object_id: int, ability_id: StringName, cost_picks: Dictionary = {}, mana_seat: int = -1) -> SubmitResult:
	var r := SubmitResult.new()
	if not can_play():
		r.error = "Keep or mulligan first."
		last_error = r.error
		return r
	if cost_picks.is_empty() and _is_human(you_seat) and not all_bots and (mana_seat < 0 or mana_seat == you_seat):
		var cc: Array = _cost_questions(object_id, ability_id).duplicate()
		## (which color, for "one mana of any color")
		var hues := engine.mana_color_choices(object_id, ability_id)
		for i in hues.size():
			cc.append({"index": "color%d" % i, "kind": "COLOR", "need": 1, "candidates": (hues[i] as Array).map(func(h: String) -> int: return MANA_COLORS.find(h)),
				"verb": "choose a color", "title": "Which color of mana?" if hues.size() == 1 else "Which color of mana? (%d of %d)" % [i + 1, hues.size()]})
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
	a.extra = {"auto_pay": true}
	if mana_seat >= 0:
		a.extra["mana_seat"] = mana_seat
	if not cost_picks.is_empty():
		a.extra["cost_picks"] = cost_picks
		var wishes: Array = []
		while cost_picks.has("color%d" % wishes.size()):
			wishes.append(MANA_COLORS[int((cost_picks["color%d" % wishes.size()] as Array)[0])])
		a.extra["color"] = wishes
		if cost_picks.has("x"):
			a.extra["x"] = int((cost_picks["x"] as Array)[0])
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


## Declares exactly these attackers (an empty array means no attack), then plays out combat. `at`: {attacker id: the planeswalker or battle
## it attacks}; the others attack the player.
func attack_with(ids: Array, at: Dictionary = {}) -> SubmitResult:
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
	a.extra = {attackers = ids, at = at}
	var r: SubmitResult = submit(a)
	if r.ok:
		choosing_attackers = false
		_pass_through_combat()
	rebuild_view()
	_carry_on()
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
	while n < 32 and not _stopped():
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
		## (online: it's the other player's turn and nothing is waiting any more, so it's theirs to go on)
		if _waiting_entries().is_empty() and _awaiting_id() == _other_seat() and engine.state.active_player_id == _other_seat() \
				and engine.state.mode == EngineEnums.EngineMode.GIVING_PRIORITY:
			break
		if not _ai_respond():
			return
	rebuild_view()
	_carry_on()


# --- Getting to the right moment (the green button, and clicking a card too early) -------------------------------------------------

func _waiting_entries() -> Array:
	return (engine.state.stack as MagicStack).entries if engine != null and engine.state.stack is MagicStack else []


## The rival cast or activated something that hasn't happened yet: you may want to answer it, so nothing is skipped past it.
## (triggered abilities just happen, whoever's they are)
func rival_waiting() -> bool:
	for e in _waiting_entries():
		if (e as StackEntry).controller_id != you_seat and (e as StackEntry).kind != StackEntry.Kind.TRIGGERED:
			return true
	return false


func _still_moving(turn: int) -> bool:
	return can_play() and engine != null and not engine.is_over() and not engine.state.draw_pending and not target_pending and not awaiting_blocks \
		and engine.state.mode == EngineEnums.EngineMode.GIVING_PRIORITY and _awaiting_id() == you_seat \
		and engine.state.active_player_id == you_seat and engine.state.turn_number == turn and not rival_waiting()


## The green button: really goes to the part of the turn it names. Upkeep and draw step triggers ("Whenever a player draws a card, ...")
## happen on the way instead of taking one press each. In a main phase or combat it stops when nothing is waiting any more, so the phase
## isn't skipped. It stops early for a choice, your draw, and anything the rival cast.
func pass_to_next_part() -> void:
	if engine == null or not can_play():
		return
	if engine.state.active_player_id != you_seat or rival_waiting():
		pass_once()
		return
	var turn := engine.state.turn_number
	var from := TableView._track_of(engine.state.phase)
	if from not in ["upkeep", "draw"] and _waiting_entries().is_empty():
		pass_once()
	for _i in 60:
		if not _still_moving(turn):
			return
		var now := TableView._track_of(engine.state.phase)
		if _waiting_entries().is_empty() and (now != from or now not in ["upkeep", "draw"]):
			return
		pass_once()


## You clicked a card that needs your main phase while it's still your upkeep or draw step, or while your own triggers are waiting: go
## there first, so the click does what you meant. Never skips a choice, something the rival cast, combat or your end step.
func settle_for(object_id: int) -> void:
	if engine == null or not _still_moving(engine.state.turn_number):
		return
	var obj: GameObject = engine.state.objects.get(object_id)
	if obj == null or obj.controller_id != you_seat or not obj.zone in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.COMMAND]:
		return
	var now := TableView._track_of(engine.state.phase)
	if now in ["combat", "end"] or (now in ["main1", "main2"] and _waiting_entries().is_empty()):
		return
	if not engine._is_land(obj) and can_use(object_id):
		return  ## there is something to do with it right now (an instant, cycling)
	pass_to_next_part()


## Why a card couldn't be played, and what to press, in plain words.
func plain_error(error: String, object_id: int = 0) -> String:
	if engine == null:
		return error
	var obj: GameObject = engine.state.objects.get(object_id)
	var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
	var nm := def.name if def != null else "That card"
	var land := obj != null and engine._is_land(obj)
	match error:
		"illegal timing", "cannot play a land", "not your priority", "not in priority":
			if engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
				return "Answer the question on screen first."
			if engine.state.active_player_id != you_seat:
				return "It's the rival's turn. %s has to wait for your turn." % nm
			if engine.state.draw_pending:
				return "Draw your card first: click your deck (bottom right)."
			if not _waiting_entries().is_empty():
				return "%s has to wait: %s hasn't happened yet. Press the green button first." % [nm, _waiting_name()]
			match TableView._track_of(engine.state.phase):
				"upkeep", "draw":
					return "%s has to wait for your main phase. Press the green Main 1 button first." % nm
				"combat":
					return "%s can't be played during combat. Press the green Main 2 button first." % nm
				"end":
					return "Your turn is ending, so %s has to wait for your next turn." % nm
			if land:
				return "You already played a land this turn. You can play %s next turn." % nm
			return "%s can't be played right now." % nm
		"you can't play lands":
			return "Something on the table stops you from playing lands."
		"can't cast it now":
			return "Something on the table stops you from casting %s right now." % nm
		"cannot pay", "Can't pay that.":
			if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
				return "You can't pay for that ability of %s right now." % nm
			if def != null and def.mana_cost != "":
				var more := engine.costly_mana(you_seat)
				var hint := " %s can make more mana, but not for free: right-click it and use it first." % more[0] if not more.is_empty() else ""
				return "Not enough mana for %s. It costs %s, from untapped lands of the right colors.%s" % [nm, def.mana_cost, hint]
			return "You can't pay for %s right now." % nm
		"no legal target", "No legal target.":
			return "%s needs a target, and there isn't one it can use right now." % nm
	return error


func _waiting_name() -> String:
	var es := _waiting_entries()
	if es.is_empty():
		return "nothing"
	var e := es[es.size() - 1] as StackEntry
	var o: GameObject = engine.state.objects.get(e.object_id if e.object_id != 0 else e.source_id)
	return (o.definition as CardDefinition).name if o != null and o.definition is CardDefinition else "something"


func resolve_stack_then_yield() -> void:
	## (what was just answered may have been the last thing you did for the other player)
	if not _swapped and _bulk == 0:
		follow()
	if engine == null or not can_play():
		return
	var n := 0
	while n < 80 and not _stopped():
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
			_carry_on()
			return
		if pid == you_seat:
			pass_priority(you_seat)
			continue
		if not _ai_respond():
			return
	rebuild_view()


func _advance_to_attackers() -> void:
	var n := 0
	while n < 40 and not _stopped():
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
	while n < 40 and not _stopped():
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
		if _awaiting_id() == you_seat and blocks_needed(you_seat):
			## (a card lets you choose how the other player's creatures block)
			if _is_human(you_seat) and not all_bots:
				blocks_seat = you_seat
				awaiting_blocks = _here(you_seat)
				rebuild_view()
				return
			_declare_planned(you_seat)
		elif _awaiting_id() == you_seat:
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
	if _is_human(pid):
		if blocks_needed(pid):
			blocks_seat = pid
			awaiting_blocks = _here(pid)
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
		blocks.extra = {blockers = AiBlocks.plan(engine, pid)}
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


## Whether that seat's choices are made at this table, and not at an online guest's.
func _here(pid: int) -> bool:
	return engine.driver_of(pid) == (home() if engine.state.puppets.size() > 0 else 0)


## The bot goes on with its turn: you answered a question of its, or you no longer control it.
func _carry_on() -> void:
	if engine == null or engine.is_over() or skip_ai or all_bots or _bulk > 0 or awaiting_blocks or target_pending or engine.state.draw_pending \
			or engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY or match_start != MatchStart.MAIN_GAME or _is_human(engine.state.active_player_id):
		return
	_finish_bot_turn(engine.state.active_player_id)


## A bot's blocks where it's the one who chooses them.
func _declare_planned(pid: int) -> void:
	var blocks := GameAction.new()
	blocks.kind = GameAction.Kind.DECLARE_BLOCKERS
	blocks.player_id = pid
	blocks.extra = {blockers = AiBlocks.plan(engine, pid)}
	var br: SubmitResult = submit(blocks)
	if not br.ok:
		dbg("Bot block rejected: %s" % br.error)
		pass_priority(pid)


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
		## Something else happened instead of the draw: on with the turn.
		if engine.library_size(you_seat) > 0 and not engine.is_over():
			if engine.state.step == EngineEnums.Step.DRAW and _awaiting_id() == you_seat:
				pass_to_next_part()
			rebuild_view()
			return {}
		dbg("Draw from empty library")
		last_error = "Library is empty."
		rebuild_view()
		return {}
	## Move on to Main 1, where cards can be played. Triggers from the draw happen on the way (pass_to_next_part); a choice or
	## something the rival casts still stops it.
	if engine.state.step == EngineEnums.Step.DRAW and _awaiting_id() == you_seat:
		pass_to_next_part()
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


## (it also stops at the main phase of any other turn that begins on the way: an extra turn)
func _pass_until_active_inner(player_id: int, max_steps: int) -> void:
	var n := 0
	var turn := engine.state.turn_number if engine != null else 0
	var on_screen := engine != null and _is_human(engine.state.active_player_id)
	while n < max_steps and not _stopped():
		n += 1
		## (you controlled only their combat phase: the rest of the turn is theirs again)
		if on_screen and engine.state.turn_number == turn and not _is_human(engine.state.active_player_id):
			return
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			return
		if engine.state.active_player_id == player_id or engine.state.turn_number != turn:
			var whose := engine.state.active_player_id
			if engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2:
				if engine.state.stack == null or (engine.state.stack as MagicStack).is_empty():
					if engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY or _awaiting_id() != whose:
						engine.priority.give(engine.state, whose)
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
	while n < 48 and not _stopped() and engine.state.active_player_id == player_id:
		n += 1
		if _restarting:
			return
		if engine.state.draw_pending:
			rebuild_view()
			return
		if _resolve_choice_if_needed():
			continue
		if _stop_for_human_decision():
			return
		## (somebody plays it on screen from here on)
		if _is_human(player_id) and not all_bots:
			return
		var pid := _awaiting_id()
		if pid != player_id:
			if pid == you_seat and blocks_needed(you_seat):
				awaiting_blocks = true
				blocks_seat = you_seat
				rebuild_view()
				return
			if blocks_needed(pid) and not engine.state.puppets.is_empty():
				_declare_planned(pid)
				continue
			pass_priority(pid)
			continue
		if blocks_needed(pid):
			_declare_planned(pid)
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
				if not _ai_holds_land(player_id, ga):
					lands.append(ga)
			elif ga.kind == GameAction.Kind.CAST_SPELL:
				if skip_cast.has(_face_key(ga)):
					continue
				var def := _action_def(ga)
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
			var spell_obj: GameObject = engine.state.objects.get(spell.object_id)
			var face := {"face": "back"} if str(spell.extra.get("face", "")) == "back" else {}
			if KeywordRules.side_of(spell.extra) == "half":
				face = {"mode": str(spell.extra["mode"])}
			var turned: bool = engine.show_as(spell_obj, face)
			var how := KeywordRules.CastCosts.bot_extra(engine.kw, player_id, spell_obj)
			if turned:
				engine.show_front(spell_obj)
			var spell_key := _face_key(spell)
			var more := not how.is_empty()
			how.merge(face)
			var cr := cast_auto(player_id, spell.object_id, how)
			if not cr.ok and more:
				cr = cast_auto(player_id, spell.object_id, face)
			if not cr.ok:
				skip_cast[spell_key] = true
			continue
		## Main phase, empty stack, nothing left to cast: equip, level up, make tokens and the like.
		if (engine.state.phase == EngineEnums.Phase.MAIN_1 or engine.state.phase == EngineEnums.Phase.MAIN_2) and (engine.state.stack == null or (engine.state.stack as MagicStack).is_empty()):
			## (a locked door it can pay for: nothing is lost by opening it)
			var doors := legal.filter(func(la: Variant) -> bool: return la is GameAction and str((la as GameAction).extra.get("special", "")) == "unlock")
			if not doors.is_empty() and submit(doors[0]).ok:
				continue
			var act_pick := _ai_pick_activation(player_id, legal, used_abilities)
			if act_pick != null:
				_ai_activate(player_id, act_pick, used_abilities)
				continue
		if attack != null:
			var foe := 1 if player_id == 0 else 0
			var going: Array = engine.CombatRules.settled_attackers(engine, AiBlocks.choose_attackers(engine, player_id, foe))
			var aims := AiBlocks.choose_aims(engine, player_id, foe, going)
			attack.extra = {attackers = going, at = aims}
			declared_attack = true
			if not submit(attack).ok and not aims.is_empty():
				attack.extra = {attackers = going}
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
	if _is_human(engine.state.active_player_id):
		return
	_finish_bot_turn(engine.state.active_player_id)


## Runs the bot's turn to the end, unless it stops for your blockers. The turn after it is played too when that one is the bot's: an extra turn,
## or yours while the bot controls you.
func _finish_bot_turn(bot_id: int) -> void:
	for _i in 12:
		ai_take_turn(bot_id)
		if _restarting or awaiting_blocks or engine.is_over() or (engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and _stop_for_human_decision()):
			return
		var next := engine.state.active_player_id
		## (you control it from here on, for its combat phase)
		if next == bot_id and _is_human(bot_id) and not all_bots and engine.state.phase == EngineEnums.Phase.COMBAT:
			rebuild_view()
			return
		pass_until_active(next if next != bot_id or _is_human(bot_id) else 1 - bot_id)
		if all_bots or engine.is_over() or engine.state.draw_pending or _is_human(engine.state.active_player_id) or engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY:
			return
		bot_id = engine.state.active_player_id


## True when player_id is being attacked (or chooses how the attacked player's creatures block), blockers haven't been declared yet
## this combat, and at least one creature could legally block (CR 509.1).
func blocks_needed(player_id: int) -> bool:
	if engine == null or engine.state == null:
		return false
	if engine.state.step != EngineEnums.Step.DECLARE_BLOCKERS:
		return false
	if not (engine.state.combat is CombatState):
		return false
	var cs := engine.state.combat as CombatState
	if cs.blocks_declared or cs.piling:
		return false
	var boss := engine.block_boss()
	if boss >= 0:
		if player_id != boss:
			return false
		player_id = engine.blocks_defender()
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
	if skip_ai or (engine.state.active_player_id != you_seat and _is_human(engine.state.active_player_id)):
		## Online: the attacker's combat carries on, played out from the attacker's seat.
		var attacker := engine.state.active_player_id
		as_seat(attacker, func() -> void: _pass_through_combat())
		_carry_on()
	elif engine.state.active_player_id == you_seat:
		_pass_through_combat()
		_carry_on()
	else:
		_finish_bot_turn(engine.state.active_player_id)
	rebuild_view()
	return r



## The card an action is about, as the face it would be cast or played as.
func _action_def(ga: GameAction) -> CardDefinition:
	var obj: GameObject = engine.state.objects.get(ga.object_id)
	var def: CardDefinition = obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null
	if def != null and def.other_half != null and KeywordRules.side_of(ga.extra) == "half":
		return def.other_half
	return def.back_face if def != null and str(ga.extra.get("face", "")) == "back" and def.back_face != null else def


func _face_key(ga: GameAction) -> String:
	return "%d%s" % [ga.object_id, KeywordRules.side_of(ga.extra)]


## The bot keeps a card that is a spell on one side and a land on the other for its spell once it has five lands.
func _ai_holds_land(player_id: int, ga: GameAction) -> bool:
	if str(ga.extra.get("face", "")) != "back":
		return false
	var obj: GameObject = engine.state.objects.get(ga.object_id)
	if obj == null or not (obj.definition is CardDefinition) or (obj.definition as CardDefinition).is_land():
		return false
	return Query.count_objects(engine.state, null, {"type": "land", "controller_id": player_id}) >= 5


## The bot's land: one that makes the colors its commander needs, untapped before tapped, a card that is only a land before one that
## could still be a spell.
func _ai_best_land(player_id: int, acts: Array) -> GameAction:
	var identity: Array = engine.commander_identity(player_id)
	var best: GameAction = acts[0]
	var best_score := -100
	for raw in acts:
		var ga := raw as GameAction
		var obj: GameObject = engine.state.objects.get(ga.object_id)
		var def := _action_def(ga)
		if def == null:
			continue
		var score := 1 if (obj.definition as CardDefinition).is_land() else -20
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
		var def := _action_def(ga)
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
			if RegEx.create_from_string("(?i)in your opening hand, you may begin the game with (?:it|him|her|them) on the battlefield").search((o.definition as CardDefinition).oracle_text) == null:
				continue
			engine.state.zones.move(int(oid), EngineEnums.ZoneId.BATTLEFIELD, pid)
			history.add_note("%s begins the game with %s on the battlefield." % [str(engine.state.players[pid].name), (o.definition as CardDefinition).name], "info")
	engine.process_zone_events()
	for shown in engine.executor.FarEffects.opening(engine):
		history.add_note(str(shown), "info")


## Abilities the bot will activate by itself: they only help it (draw, tokens, counters, equip ...), never lose a card or a loop.
const AI_SAFE_EFFECTS := ["DRAW", "CREATE_TOKEN", "SCRY", "SURVEIL", "GAIN_LIFE", "PUT_COUNTER", "ATTACH", "LOOK_TOP", "EXPLORE",
	"AMASS", "PROLIFERATE", "INCUBATE", "ADAPT", "BOLSTER", "FABRICATE", "CONNIVE", "MANIFEST", "POPULATE", "GET_ENERGY", "REORDER_TOP"]
const AI_BAD_COSTS := ["SACRIFICE_SELF", "SACRIFICE", "DISCARD", "PAY_LIFE", "REMOVE_COUNTER", "RETURN_OWN", "TAP_PERMANENTS",
	"UNTAP_PERMANENTS", "PAY_ENERGY", "ADD_COUNTER", "EXILE_FROM_GRAVEYARD"]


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
			if kind in AI_BAD_COSTS or (kind == "PART" and (ab.restrictions.has("LOYALTY") or not AbilityCosts.bot_ok((c as AbilityCost).part))):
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
