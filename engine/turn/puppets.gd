extends RefCounted
## Controlling another player (CR 723): whoever does makes every choice and decision that player would make and sees what they see, and pays only
## with what is that player's. The game itself doesn't change: the actions and answers are still that player's own.
##   GameState.puppets        what holds now, {who, by, until}: TURN (this turn of theirs), COMBAT (this combat phase), SEARCH (while they look
##                            through a library), or a stack id: while that spell or ability is resolving
##   GameState.puppet_orders  what waits for the next turn or combat phase that player really has (CR 723.1b), {who, by, until: TURN | COMBAT, again}
## The newest one is the one that works (CR 723.1a). `again`: they take an extra turn after that one.
## No class_name: preload it (RulesEngine.Puppets).

static func order(engine: RulesEngine, who: int, by: int, until: String, again: bool = false) -> void:
	engine.state.puppet_orders.append({"who": who, "by": by, "until": until, "again": again})


## Whose hands a seat is in: its own player's, or those of whoever controls that player.
static func driver_of(engine: RulesEngine, pid: int) -> int:
	var seat := pid
	for _i in engine.state.players.size():
		var by := seat
		for row in engine.state.puppets:
			if int(row["who"]) == seat and _holds(engine.state, row):
				by = int(row["by"])
		if by == seat:
			break
		seat = by
	return seat


static func _holds(st: GameState, row: Dictionary) -> bool:
	if int(row["by"]) >= st.players.size() or st.players[int(row["by"])].lost:
		return false
	if not (row["until"] is int):
		return true
	return st.acting.any(func(e: StackEntry) -> bool: return e.stack_id == int(row["until"])) \
		or (st.pending_decision is PlayerDecision and (st.pending_decision as PlayerDecision).stack_id == int(row["until"]))


static func take(engine: RulesEngine, who: int, by: int, until: Variant) -> void:
	engine.state.puppets.append({"who": who, "by": by, "until": until})
	settle(engine)


## (`until`: only the rows that last that long; null: every one)
static func let_go(engine: RulesEngine, until: Variant) -> void:
	if engine.state.puppets.is_empty():
		return
	engine.state.puppets = engine.state.puppets.filter(func(row: Dictionary) -> bool: return typeof(row["until"]) != typeof(until) or row["until"] != until)
	settle(engine)


## The turn of the active player begins (KeywordRules.on_new_turn).
static func on_new_turn(engine: RulesEngine) -> void:
	let_go(engine, "TURN")
	let_go(engine, "COMBAT")
	_begin(engine, "TURN")


## A step begins (TurnManager._enter_current_step).
static func at_step(engine: RulesEngine) -> void:
	if engine.state.step == EngineEnums.Step.BEGIN_COMBAT:
		let_go(engine, "COMBAT")
		_begin(engine, "COMBAT")
	elif engine.state.phase != EngineEnums.Phase.COMBAT:
		let_go(engine, "COMBAT")


static func _begin(engine: RulesEngine, until: String) -> void:
	var st := engine.state
	var who := st.active_player_id
	var left: Array = []
	for row in st.puppet_orders:
		if int(row["who"]) != who or str(row["until"]) != until:
			left.append(row)
			continue
		## ("After that turn, that player takes an extra turn.")
		if bool(row.get("again", false)):
			st.extra_turns.insert(0, {"pid": who, "lose": false, "skip": []})
		if int(row["by"]) != who and not st.players[int(row["by"])].lost:
			take(engine, who, int(row["by"]), until)
			st.log.append(EngineEnums.EventType.NOTE, int(row["by"]), {"text": "%s controls %s during this %s." % [st.players[int(row["by"])].name, st.players[who].name,
				"turn" if until == "TURN" else "combat phase"]})
	st.puppet_orders = left


## Who is asked on screen: the players whose hands somebody at a screen is in. What it was before is put back when nobody controls anybody.
static func settle(engine: RulesEngine) -> void:
	if engine.state.puppets.is_empty():
		if not engine.own_seats.is_empty():
			engine.interactive_seats = engine.own_seats["asked"]
			engine.manual_draw_seats = engine.own_seats["draw"]
			engine.own_seats = {}
		return
	if engine.own_seats.is_empty():
		engine.own_seats = {"asked": engine.interactive_seats, "draw": engine.manual_draw_seats}
	var asked: Array = engine.own_seats["asked"]
	engine.interactive_seats = range(engine.state.players.size()).filter(func(s: int) -> bool: return asked.has(driver_of(engine, s)))
	engine.manual_draw_seats = (engine.own_seats["draw"] as Array).filter(func(s: int) -> bool: return driver_of(engine, s) == s)


# --- Searching (Opposition Agent) ---------------------------------------------------------------------------------------------------------------

## Effects that look through a library; the player who does it (AbilityExecutor._apply, by SwiftEffects.before).
const SEARCHES := ["SEARCH_LIBRARY", "SEARCH", "SEEK", "SEARCH_LIB_GY_NAMED", "CLARION", "CLANS", "TRANSMUTE"]


## "You control your opponents while they're searching their libraries." (static `search_boss`)
## "While an opponent is searching their library, they exile each card they find. You may play those cards for as long as they remain exiled, and you may
## spend mana as though it were mana of any color to cast them." (static `search_loot`): GameState.found_by is set while the effect runs, and
## ZoneManager.move sends what leaves that library where it says.
static func agent(engine: RulesEngine, searcher: int, key: String) -> GameObject:
	var best: GameObject = null
	for pair in RulesEngine.RuleWords.standing(engine.state, key):
		var o: GameObject = pair[0]
		if o.controller_id != searcher and (best == null or o.timestamp > best.timestamp):
			best = o
	return best


## Whether somebody is watching.
static func search_begins(engine: RulesEngine, searcher: int) -> bool:
	let_go(engine, "SEARCH")
	var boss := agent(engine, searcher, "search_boss")
	var loot := agent(engine, searcher, "search_loot")
	if loot != null:
		engine.state.found_by = {"who": searcher, "by": loot.controller_id, "source": loot.object_id}
	if boss != null:
		take(engine, searcher, boss.controller_id, "SEARCH")
	return boss != null or loot != null


static func search_ends(engine: RulesEngine) -> void:
	engine.state.found_by = {}
	if not engine.asking():
		let_go(engine, "SEARCH")


## What a card found that way is, in exile: the Agent's controller may play it.
static func found(st: GameState, card: GameObject) -> void:
	card.marks["permits"] = [{"pid": int(st.found_by["by"]), "until": "EXILED", "turn": st.turn_number, "late": false, "source": int(st.found_by["source"]),
		"holder": int(st.found_by["by"]), "any": "COLOR"}]
	card.marks["exiled_with"] = int(st.found_by["source"])
