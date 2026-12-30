extends RefCounted
## What the sentences of ShortWords (engine/cards/short_words.gd) do:
##   EXPLORE {self | target | trigger_object | each ..., n}  each of those permanents explores, n times (CR 701.44)
##   CONNIVE {..., n}                 each of those creatures connives n (CR 701.50)
##   PICK_ONE {options, link, prompt, optional}  its controller picks one of the words; what follows is read once for every word, each effect
##                                    with `if_picked` {link, is}: only those of the word picked happen (`picked`)
##   PICK_NUMBER {min, max, who}      a number is chosen; {"expr": "PICKED_NUMBER"} is that number
##   EACH_PICKS {who, query, n, noun} each of those players chooses n of their own permanents: the query word `picked` is true for the
##                                    chosen ones, false for all others
##   AGAIN {do, n}                    "repeat this process": `do` is what came before; with no n it can go on as long as its own gate allows
##   FLIP_COINS {n, stop}             n coins (until one is lost with `stop`): {"expr": "FLIPS_WON"} and {"expr": "FLIPS_LOST"}
##   DOUBLE_LIFE {who}                life totals are doubled (CR 701.10d)
##   SWAP_ZONES {with}                its controller's library and graveyard, or library and hand, trade places
##   NO_MANA {who}                    they lose all unspent mana
##   BECOME_BLOCKED {target | each}   attacking creatures become blocked, by nothing (CR 509.1h)
##   POPULATE {tapped, attacking}     a copy of a creature token of its controller's choice (CR 701.36)
##   COUNTER_ALL {what, whose, other} every spell or ability like that on the stack is countered; {"expr": "COUNTERED"} is how many were
##   PAY_ANY {what, link, may, who, times}  any amount of LIFE, of MANA, or of one color of mana is paid, or with `times` a cost any number of times:
##                                    {"expr": "PICKED_NUMBER"} is how much in all, {"expr": "PAID_BY"} how much by its controller (or the player
##                                    whose part is being done); `link` = more than 0
##   BALANCE {parts}                  for each part ({zone, query, noun}) every player gives up what they have more of than the player with the fewest
##   PLOT_CARDS {}                    the cards just exiled become plotted (CR 718)
##   SHOW_HAND {who}                  they reveal their hand
##   SADDLED_NOW {self | target | trigger_object}   it becomes saddled until end of turn (CR 702.171b)
##   SHOW_DRAWN {}                    the card its controller just drew is revealed: it's "that card" for `if_revealed` and REVEALED_MV
##   DISCARD_SHOWN {}                 they discard that card
##   NO_MONARCH {who}                 they can't become the monarch this turn
##   SHUFFLE_IN {parts, who}          they shuffle those cards and permanents they own into their library: each part is {zone, filter, n (up to; all when
##                                    missing), must}; {"expr": "SHUFFLED_IN"} is how many went, for its controller
## No class_name: preload it (ShortEffects).

const KINDS := ["EXPLORE", "CONNIVE", "PICK_ONE", "PICK_NUMBER", "EACH_PICKS", "AGAIN", "FLIP_COINS", "DOUBLE_LIFE", "SWAP_ZONES", "NO_MANA",
	"BECOME_BLOCKED", "POPULATE", "COUNTER_ALL", "BALANCE", "PAY_ANY", "SADDLED_NOW", "PLOT_CARDS", "SHOW_HAND", "SHOW_DRAWN", "DISCARD_SHOWN", "NO_MONARCH", "SHUFFLE_IN"]
const DiceEffects = preload("res://engine/abilities/dice_effects.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const BATTLEFIELD := EngineEnums.ZoneId.BATTLEFIELD


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	match str(fx.kind):
		"EXPLORE", "CONNIVE":
			_one_by_one(ex, engine, entry, source, fx)
		"PICK_ONE":
			_pick_one(ex, engine, entry, source, fx)
		"PICK_NUMBER":
			_pick_number(ex, engine, entry, source, fx)
		"EACH_PICKS":
			_each_picks(ex, engine, entry, source, fx)
		"AGAIN":
			_again(ex, engine, entry, source, fx)
		"FLIP_COINS":
			var won := 0
			var lost := 0
			var sure := engine.coins_are_won(entry.controller_id)
			for _i in clampi(ex._value(engine, entry, source, fx.params.get("n", 1)), 0, 1000):
				## ("... until you lose a flip": one coin at a time, so only the first is won for sure)
				var heads := engine.flip_coin(entry.controller_id, sure and (_i == 0 or not bool(fx.params.get("stop", false))))
				won += 1 if heads else 0
				lost += 0 if heads else 1
				RulesEngine.Events.tell(engine, "EV_COIN", {"player": entry.controller_id, "is": {"won": heads}})
				if not heads and bool(fx.params.get("stop", false)):
					break
			entry.ctx["flips_won"] = won
			entry.ctx["flips_lost"] = lost
			ex._note(engine, entry.controller_id, "Coin flips: %d won, %d lost." % [won, lost])
		"SHOW_DRAWN":
			_show_drawn(ex, engine, entry)
		"DISCARD_SHOWN":
			var held: GameObject = engine.state.objects.get(int(entry.ctx.get("revealed_id", 0)))
			if held != null and held.zone == EngineEnums.ZoneId.HAND:
				engine.discard_card(held.owner_id, held.object_id)
		"NO_MONARCH":
			for seat in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				engine.state.no_monarch[int(seat)] = engine.state.turn_number
		"PLOT_CARDS":
			for id in entry.ctx.get("moved_ids", [entry.ctx.get("last_moved", 0)]):
				var plan: GameObject = engine.state.objects.get(int(id))
				if plan != null and plan.zone == EngineEnums.ZoneId.EXILE and not (plan.definition is CardDefinition and (plan.definition as CardDefinition).is_land()):
					plan.exile_cast = "plot"
					plan.plotted_turn = engine.state.turn_number
					plan.face_down = false
					if engine.triggers != null:
						engine.triggers.fire_object_event(engine, "PLOTTED", plan, {player_id = plan.owner_id, object_id = plan.object_id})
		"SHOW_HAND":
			for seat in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(seat))
				ex._note(engine, int(seat), "Hand revealed: %s." % ", ".join(PackedStringArray((hand.object_ids if hand != null else []).map(func(c: Variant) -> String: return ex._name_of(engine, int(c))))))
		"POPULATE":
			_populate(ex, engine, entry, source, fx)
		"COUNTER_ALL":
			_counter_all(engine, entry, fx)
		"PAY_ANY":
			_pay_any(ex, engine, entry, fx)
		"BALANCE":
			_balance(ex, engine, entry, source, fx)
		"SADDLED_NOW":
			for mount in ex._affected(engine, entry, source, fx):
				(mount as GameObject).marks["saddled_turn"] = engine.state.turn_number
				if engine.triggers != null:
					engine.triggers.fire_object_event(engine, "SADDLED", mount, engine.triggers._ctx_for(engine, mount))
		"DOUBLE_LIFE":
			for pid in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				engine.gain_life(int(pid), engine.state.players[int(pid)].life)
		"SWAP_ZONES":
			_swap(engine, entry, str(fx.params.get("with", "GRAVEYARD")))
		"SHUFFLE_IN":
			_shuffle_in(ex, engine, entry, source, fx)
		"NO_MANA":
			for pid2 in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
				if engine.state.players[int(pid2)].mana is ManaPool:
					var drained := engine.state.players[int(pid2)].mana as ManaPool
					var gone := {int(pid2): drained.w + drained.u + drained.b + drained.r + drained.g + drained.colorless
						+ drained.restricted.reduce(func(sum: int, row: Dictionary) -> int: return sum + int(row["n"]), 0)}
					drained.empty()
					AbilityExecutor.DipperEffects.MerlinEffects.burnt(engine, gone)
		"BECOME_BLOCKED":
			if engine.state.combat is CombatState:
				var fight: CombatState = engine.state.combat
				for o in ex._affected(engine, entry, source, fx):
					var oid := (o as GameObject).object_id
					if fight.attacker_ids.has(oid) and not fight.was_blocked(oid):
						fight.blockers[oid] = [0]
						engine.triggers.became_blocked(engine, o)


## `if_picked` {link, is}: is that the word that was picked?
static func picked(entry: StackEntry, gate: Dictionary) -> bool:
	return entry.choices.has(str(gate["link"])) and typeof(entry.choices[str(gate["link"])]) != TYPE_BOOL and int(entry.choices[str(gate["link"])]) == int(gate["is"])


# --- Explore, connive -------------------------------------------------------------------------------------------------------------------

## One permanent after the other, each as often as it says. A question halfway leaves off at that one (entry.ctx keeps where it was).
static func _one_by_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var key := "turns_%d" % entry.cursor
	if not entry.ctx.has(key):
		var who: Array = []
		if fx.params.is_empty() or not ["self", "target", "trigger_object", "each", "attached", "moved", "created", "obj"].any(func(w: String) -> bool: return fx.params.has(w)):
			who = [source] if source != null and source.zone == BATTLEFIELD else []
		else:
			who = ex._affected(engine, entry, source, fx)
		var n := ex._value(engine, entry, source, fx.params.get("n", 1))
		var turns: Array = []
		for o in who:
			if str(fx.kind) == "CONNIVE":
				if n > 0:
					turns.append({"id": (o as GameObject).object_id, "pid": (o as GameObject).controller_id, "n": n})
				continue
			## "If a creature you control would explore, instead it explores, then it explores again." / "... instead you scry 1, then that
			## creature explores."
			var times := maxi(0, n)
			var first_look := 0
			for pair in RulesEngine.RuleWords.standing(engine.state, "explore_more"):
				if (pair[0] as GameObject).controller_id == (o as GameObject).controller_id:
					if str(pair[1]["explore_more"]) == "AGAIN":
						times *= 2
					else:
						first_look += 1
			for _i in mini(times, 1000):
				turns.append({"id": (o as GameObject).object_id, "pid": (o as GameObject).controller_id, "scry": first_look})
		entry.ctx[key] = {"turns": turns, "at": 0}
	var kept: Dictionary = entry.ctx[key]
	while int(kept["at"]) < (kept["turns"] as Array).size():
		var turn: Dictionary = (kept["turns"] as Array)[int(kept["at"])]
		var link := "%s_%d_%d" % [str(fx.kind).to_lower(), entry.cursor, int(kept["at"])]
		if not (_explore(ex, engine, entry, turn, link) if str(fx.kind) == "EXPLORE" else _connive(ex, engine, entry, turn, link)):
			return
		kept["at"] = int(kept["at"]) + 1
	entry.ctx.erase(key)


## CR 701.44a: its controller reveals their top card; a land goes to their hand, otherwise a +1/+1 counter and the card stays or goes to the
## graveyard. false = waiting for an answer.
static func _explore(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, turn: Dictionary, link: String) -> bool:
	var who: GameObject = engine.state.objects.get(int(turn["id"]))
	if who == null:
		return true
	var here := who.zone == BATTLEFIELD
	var pid := int(turn["pid"])
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
	while int(turn.get("scry", 0)) > 0 and lib != null and not lib.is_empty():
		var seen: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
		var down := ex._ask_yes_no(engine, entry, pid, "%s_scry_%d" % [link, int(turn["scry"])], "Scry: put %s on the bottom of your library? (No keeps it on top.)" % ex._name_of(engine, seen.object_id), [seen.object_id])
		if down.s == "paused":
			return false
		if down.s == "picked" and bool(down.value):
			engine.put_library_bottom(seen.object_id, pid)
		engine.note_fact(pid, "scried")
		turn["scry"] = int(turn["scry"]) - 1
	if lib == null or lib.is_empty():
		## (no card to reveal: it isn't a land, so the counter is still put on it, CR 701.44b)
		if here:
			engine.add_counters(who, "+1/+1", 1)
			ex._explored(engine, who)
		return true
	var top_id := int(lib.object_ids[0])
	var top: GameObject = engine.state.objects.get(top_id)
	var def := top.definition as CardDefinition if top != null and top.definition is CardDefinition else null
	if def == null:
		return true
	if def.is_land():
		engine.state.zones.move(top_id, EngineEnums.ZoneId.HAND, pid)
		ex._explored(engine, who, top)
		return true
	var ans := ex._ask_yes_no(engine, entry, pid, link, "%s explores: %s is not a land. Put it into your graveyard? (No leaves it on top.)" % [
		ex._name_of(engine, who.object_id), def.name], [top_id])
	if ans.s == "paused":
		return false
	if here:
		engine.add_counters(who, "+1/+1", 1)
	if ans.s == "picked" and bool(ans.value):
		engine.state.zones.move(top_id, EngineEnums.ZoneId.GRAVEYARD, pid)
	ex._explored(engine, who, top)
	return true


## CR 701.50e: draw N, discard N, a +1/+1 counter for each nonland card discarded that way. It still happens when the creature has left
## (CR 701.50c: its last controller does it), just without counters.
static func _connive(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, turn: Dictionary, link: String) -> bool:
	var who: GameObject = engine.state.objects.get(int(turn["id"]))
	var pid := int(turn["pid"])
	if not turn.has("drawn"):
		## "If a creature you control would connive, instead you draw a card, then that creature connives."
		for rule in RulesEngine.RuleWords.standing(engine.state, "connive_draw"):
			if (rule[0] as GameObject).controller_id == pid:
				engine.draw_card(pid)
		for _i in int(turn["n"]):
			engine.draw_card(pid)
		turn["drawn"] = true
		turn["given"] = []
	var hand: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid)
	var given: Array = turn["given"]
	var need := mini(int(turn["n"]), hand.object_ids.size())
	while given.size() < need:
		var options: Array = []
		for oid in hand.object_ids:
			if not given.has(int(oid)):
				options.append(ex._card_option(engine, int(oid)))
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [link, given.size()], "%s connives: discard a card%s." % [
			ex._name_of(engine, int(turn["id"])), "" if need == 1 else " (%d of %d)" % [given.size() + 1, need]], options)
		if ans.s == "paused":
			return false
		var pick := int(ans.value) if ans.s == "picked" else ex._cheapest_in_hand(engine, pid, given)
		if not hand.object_ids.has(pick):
			break
		given.append(pick)
	var grow := 0
	for id in given:
		var card: GameObject = engine.state.objects.get(int(id))
		if card != null and card.definition is CardDefinition and not (card.definition as CardDefinition).is_land():
			grow += 1
		engine.discard_card(pid, int(id))
	if who != null and who.zone == BATTLEFIELD:
		if grow > 0:
			engine.add_counters(who, "+1/+1", grow)
		## "Whenever a creature you control connives" (CR 701.50f)
		if engine.triggers != null:
			engine.triggers.fire_object_event(engine, "CONNIVED", who, engine.triggers._ctx_for(engine, who))
	return true


# --- Choosing a word, a number, permanents ----------------------------------------------------------------------------------------------

## The card its controller drew last in this resolution, revealed (nothing when the draw became something else).
static func _show_drawn(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	for k in ["revealed_id", "revealed_mv", "revealed_power", "revealed_toughness"]:
		entry.ctx.erase(k)
	var moved: Array = entry.ctx.get("moved_ids", [])
	for i in range(moved.size() - 1, -1, -1):
		var card: GameObject = engine.state.objects.get(int(moved[i]))
		if card == null or card.zone != EngineEnums.ZoneId.HAND or card.owner_id != entry.controller_id:
			continue
		var d := card.definition as CardDefinition
		entry.ctx["revealed_id"] = card.object_id
		entry.ctx["revealed_mv"] = d.cmc if d != null else 0
		entry.ctx["revealed_power"] = int(d.power) if d != null and d.power.is_valid_int() else 0
		entry.ctx["revealed_toughness"] = int(d.toughness) if d != null and d.toughness.is_valid_int() else 0
		ex._note(engine, entry.controller_id, "Drew and revealed %s." % ex._name_of(engine, card.object_id))
		return


static func _pick_one(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var link := str(fx.params["link"])
	var words: Array = fx.params["options"]
	var options: Array = []
	for i in words.size():
		## (something that can't be done can't be chosen, CR 608.2d)
		if bool(fx.params.get("able", false)) and not _can_do(engine, entry, source, link, i):
			continue
		options.append({"value": i, "label": str(words[i]).substr(0, 1).to_upper() + str(words[i]).substr(1), "detail": ""})
	if options.is_empty():
		options.append({"value": 0, "label": str(words[0]), "detail": ""})
	if options.size() == 1 and bool(fx.params.get("able", false)):
		entry.choices[link] = options[0]["value"]
		return
	var may := bool(fx.params.get("optional", false))
	var ans := ex._ask(engine, entry, entry.controller_id, link, str(fx.params.get("prompt", "Choose one.")), options, may)
	if ans.s == "paused" or ans.s == "declined":
		return
	if ans.s != "picked":
		entry.choices[link] = _best_word(ex, engine, entry, source, link, words.size())
		if not options.any(func(o: Dictionary) -> bool: return int(o["value"]) == int(entry.choices[link])):
			entry.choices[link] = options[0]["value"]
	ex._note(engine, entry.controller_id, "Chosen: %s." % str(words[int(entry.choices[link])]))


## The word that does the rival's side the most good: what each of them would destroy, take back or boost.
## Whether the first effect of that choice can happen ("discard a card or sacrifice a land").
static func _can_do(engine: RulesEngine, entry: StackEntry, source: GameObject, link: String, i: int) -> bool:
	for k in range(entry.cursor + 1, entry.effects.size()):
		var f := entry.effects[k] as AbilityEffect
		var gate: Dictionary = f.params.get("if_picked", {}) if f != null else {}
		if not gate.is_empty() and str(gate["link"]) == link and int(gate["is"]) == i:
			return AbilityExecutor.SeatEffects._able(engine, entry, source, [{"kind": str(f.kind), "params": f.params}], entry.controller_id)
	return true


static func _best_word(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, link: String, n: int) -> int:
	var score: Array = []
	score.resize(n)
	score.fill(0.0)
	for i in range(entry.cursor + 1, entry.effects.size()):
		var f := entry.effects[i] as AbilityEffect
		var gate: Dictionary = f.params.get("if_picked", {}) if f != null else {}
		if gate.is_empty() or str(gate["link"]) != link:
			continue
		var at := int(gate["is"])
		var q: Variant = f.params.get("query", f.params.get("each", f.params.get("filter")))
		if not (q is Dictionary):
			continue
		if str(f.kind) in ["DESTROY_ALL", "EXILE_ALL", "MOVE_ALL", "BOUNCE_ALL", "TAP_EACH"]:
			for o in ex._each(engine, entry, source, q):
				var obj: GameObject = o
				var worth := 1.0 + (float((obj.definition as CardDefinition).cmc) if obj.definition is CardDefinition else 0.0)
				score[at] += worth if obj.controller_id != entry.controller_id else -worth
		else:
			for zn in [EngineEnums.ZoneId.GRAVEYARD, EngineEnums.ZoneId.LIBRARY, EngineEnums.ZoneId.HAND]:
				for oid in engine.state.zones.get_zone(zn, entry.controller_id).object_ids:
					var card: GameObject = engine.state.objects.get(oid)
					if card != null and Query._matches(card, source if source != null else card, _plain(q)):
						score[at] += {EngineEnums.ZoneId.GRAVEYARD: 1.0, EngineEnums.ZoneId.LIBRARY: 0.1}.get(zn, 0.0)
	return score.find(score.max())


static func _plain(q: Dictionary) -> Dictionary:
	var out := q.duplicate()
	for k in ["zone", "controller", "picked", "just_moved"]:
		out.erase(k)
	return out


static func _pick_number(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var low := int(fx.params.get("min", 0))
	var high := int(fx.params.get("max", 20))
	var pid := entry.controller_id
	var seats: Array = ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER")))
	if not seats.is_empty():
		pid = int(seats[0])
	var options: Array = []
	for i in range(low, high + 1):
		options.append({"value": i, "label": str(i), "detail": ""})
	var ans := ex._ask(engine, entry, pid, "number_%d" % entry.cursor, "Choose a number.", options)
	if ans.s == "paused":
		return
	var n := int(ans.value) if ans.s == "picked" else _best_number(ex, engine, entry, source, low, high)
	entry.ctx["picked_number"] = n
	ex._note(engine, pid, "Chosen: %d." % n)


## (the number for which what follows destroys the most of the other side's and the least of its own; a middling one otherwise)
static func _best_number(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, low: int, high: int) -> int:
	var best := low
	var best_score := -1000000.0
	for n in range(low, high + 1):
		entry.ctx["picked_number"] = n
		var score := 0.0
		for i in range(entry.cursor + 1, entry.effects.size()):
			var f := entry.effects[i] as AbilityEffect
			if f == null or not str(f.kind) in ["DESTROY_ALL", "EXILE_ALL"]:
				continue
			for o in ex._each(engine, entry, source, f.params.get("query", {})):
				score += (1.0 if (o as GameObject).controller_id != entry.controller_id else -1.0) * (1.0 + engine.power_of(o))
		if score > best_score:
			best_score = score
			best = n
	entry.ctx.erase("picked_number")
	return best


static func _each_picks(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var chosen: Array = []
	var seats: Array = ex._players_for(engine, entry, str(fx.params.get("who", "EACH_PLAYER")))
	## (in turn order, starting with whoever's turn it is, CR 101.4)
	var count := engine.state.players.size()
	seats.sort_custom(func(a: int, b: int) -> bool:
		return posmod(a - engine.state.active_player_id, count) < posmod(b - engine.state.active_player_id, count))
	for raw in seats:
		var pid := int(raw)
		var q: Dictionary = (fx.params["query"] as Dictionary).duplicate()
		var anyones := bool(fx.params.get("anyones", false))
		if not anyones:
			q["controller_id"] = pid
		var open: Array = ex._each(engine, entry, source, q)
		## ("each player chooses a creature": the bot takes one of a rival's)
		if anyones:
			open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return a.controller_id != pid and b.controller_id == pid)
		var n := mini(open.size(), maxi(0, ex._value(engine, entry, source, fx.params.get("n", 1))))
		if n >= open.size():
			for o in open:
				chosen.append((o as GameObject).object_id)
			continue
		var got: Array = []
		var keeps := bool(fx.params.get("keep", false))
		if not anyones:
			open.sort_custom(func(a: GameObject, b: GameObject) -> bool:
				var va := engine.power_of(a) + ((a.definition as CardDefinition).cmc if a.definition is CardDefinition else 0)
				var vb := engine.power_of(b) + ((b.definition as CardDefinition).cmc if b.definition is CardDefinition else 0)
				return va > vb if keeps else va < vb)
		while got.size() < n:
			var options: Array = []
			for o2 in open:
				if not got.has((o2 as GameObject).object_id):
					options.append(ex._card_option(engine, (o2 as GameObject).object_id))
			var ans := ex._ask(engine, entry, pid, "own_%d_%d_%d" % [entry.cursor, pid, got.size()], "Choose %s you control%s%s." % [
				str(fx.params.get("noun", "a permanent")), "" if n == 1 else " (%d of %d)" % [got.size() + 1, n],
				": the others go" if keeps else ""], options)
			if ans.s == "paused":
				return
			got.append(int(ans.value) if ans.s == "picked" else int((options[0] as Dictionary)["value"]))
		chosen.append_array(got)
	entry.ctx["picked_ids"] = chosen


## "Shuffle your hand, your graveyard, and all permanents you own into your library", "Shuffle a card from your hand into your library":
## what goes is picked first, then all of it goes at once (CR 701.24).
static func _shuffle_in(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var going := {}
	for raw in ex._players_for(engine, entry, str(fx.params.get("who", "CONTROLLER"))):
		var pid := int(raw)
		var mine: Array = []
		var k := 0
		for part in fx.params["parts"]:
			k += 1
			var here: Array = []
			var zone: Zone = engine.state.zones.get_zone(Query._zone_id(str(part["zone"])), pid)
			var filter: Dictionary = PlayEffects._settled(ex, engine, entry, source, part.get("filter", {}))
			for id in (zone.object_ids.duplicate() if zone != null else []):
				var o: GameObject = engine.state.objects.get(int(id))
				if o != null and o.owner_id == pid and (filter.is_empty() or Query._matches(o, ex._ref(entry, source), filter)):
					here.append(int(id))
			if not part.has("n"):
				mine.append_array(here)
				continue
			var most := mini(here.size(), maxi(0, ex._value(engine, entry, source, part["n"])))
			var must := bool(part.get("must", false))
			var got: Array = []
			while got.size() < most:
				var options: Array = []
				for id2 in here:
					if not got.has(id2):
						options.append(ex._card_option(engine, id2))
				var ans := ex._ask(engine, entry, pid, "into_%d_%d_%d_%d" % [entry.cursor, pid, k, got.size()], "Shuffle a card from your %s into your library (%d of %s%d)."
					% [str(part["zone"]).to_lower(), got.size() + 1, "" if must else "up to ", most], options, not must)
				if ans.s == "paused":
					return
				if ans.s == "picked":
					got.append(int(ans.value))
				elif ans.s == "auto":
					## (a bot gives back what it must, starting with its last card; from its graveyard it takes everything back)
					if not must and str(part["zone"]) == "HAND":
						break
					got.append(int((options[-1] as Dictionary)["value"]))
				else:
					break
			mine.append_array(got)
		going[pid] = mine
	var went := {}
	for pid2 in going:
		went[pid2] = 0
		for id3 in going[pid2]:
			if engine.state.objects.has(id3):
				engine.state.zones.move(int(id3), EngineEnums.ZoneId.LIBRARY, int(pid2))
				went[pid2] = int(went[pid2]) + 1
	for pid3 in going:
		engine.shuffle_library(int(pid3))
	entry.ctx["shuffled_in"] = went


# --- The rest ---------------------------------------------------------------------------------------------------------------------------

static func _populate(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var pid := entry.controller_id
	var mine: Array = ex._permanents_of(engine, pid, "Creature").filter(func(o: GameObject) -> bool: return o.is_token)
	## (left to itself: the strongest one, but not a 0/0 whose copy would die at once)
	var lives := func(o: GameObject) -> int: return 0 if str((o.definition as CardDefinition).toughness) == "0" else 1
	mine.sort_custom(func(a: GameObject, b: GameObject) -> bool: return lives.call(a) * 1000 + engine.power_of(a) > lives.call(b) * 1000 + engine.power_of(b))
	if mine.is_empty():
		return
	var options: Array = []
	var seen: Array = []
	for o in mine:
		if not seen.has((o as GameObject).definition):
			seen.append((o as GameObject).definition)
			options.append(ex._card_option(engine, (o as GameObject).object_id))
	var ans := ex._ask(engine, entry, pid, "populate_%d" % entry.cursor, "Populate: choose a creature token to copy.", options)
	if ans.s == "paused":
		return
	var of: GameObject = engine.state.objects.get(int(ans.value) if ans.s == "picked" else (mine[0] as GameObject).object_id)
	if of == null:
		return
	var made := ex._spawn_token(engine, pid, of.definition as CardDefinition)
	if made == null:
		return
	entry.ctx["last_created"] = made.object_id
	(entry.ctx.get_or_add("created_ids", []) as Array).append(made.object_id)
	for t in [made] + ex.more_tokens(engine, pid, of.definition as CardDefinition):
		var token: GameObject = t
		token.tapped = token.tapped or bool(fx.params.get("tapped", false))
		## (attacking the player ~ attacks, never declared as an attacker, CR 508.4)
		if bool(fx.params.get("attacking", false)) and engine.state.combat is CombatState:
			(engine.state.combat as CombatState).join(token.object_id, source.object_id if source != null else 0)


static func _counter_all(engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var gone := 0
	for e in (engine.state.stack as MagicStack).entries.duplicate():
		var on := e as StackEntry
		if on.stack_id == entry.stack_id:
			continue
		var is_spell := on.object_id != 0
		if is_spell != (str(fx.params.get("what", "SPELLS")) == "SPELLS"):
			continue
		if str(fx.params.get("whose", "")) == "OPPONENT" and on.controller_id == entry.controller_id:
			continue
		## ("Exile all other spells": not countered, so "can't be countered" is no help)
		if bool(fx.params.get("exile", false)):
			(engine.state.stack as MagicStack).remove_by_stack_id(on.stack_id)
			if engine.state.objects.has(on.object_id):
				engine.state.zones.move(on.object_id, EngineEnums.ZoneId.EXILE)
			gone += 1
		elif engine.counter_entry(on.stack_id):
			gone += 1
	entry.ctx["countered_n"] = gone


static func _pay_any(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> void:
	var link := str(fx.params.get("link", "paid_any"))
	var what := str(fx.params.get("what", "LIFE"))
	var times := bool(fx.params.get("times", false))
	var word := "life" if what == "LIFE" else ("mana" if what == "MANA" else what)
	var seats: Array = [entry.controller_id]
	if fx.params.has("who"):
		## (starting with its controller, in turn order)
		seats = ex._players_for(engine, entry, str(fx.params["who"]))
		var count := engine.state.players.size()
		seats.sort_custom(func(a: int, b: int) -> bool: return posmod(a - entry.controller_id, count) < posmod(b - entry.controller_id, count))
	var paid := {}
	var sum := 0
	for raw in seats:
		var pid := int(raw)
		var most := 0
		if what == "LIFE":
			most = maxi(0, engine.state.players[pid].life) if engine.state.players[pid].can_pay(1) else 0
		elif what == "MANA":
			most = engine.max_x_for(pid, ManaCost.parse("{0}"))
		else:
			while most < 99 and engine.can_afford(pid, ManaCost.parse(what.repeat(most + 1))):
				most += 1
		paid[pid] = 0
		if most <= 0:
			continue
		var options: Array = []
		for i in range(0, most + 1):
			options.append({"value": i, "label": str(i), "detail": ""})
		var told := "Pay %s how many times?" % what if times else "Pay how much %s?%s" % [word, " (%d so far)" % sum if seats.size() > 1 else ""]
		var ans := ex._ask(engine, entry, pid, "%s_much%s" % [link, "" if seats.size() == 1 else "_%d" % pid], told, options)
		if ans.s == "paused":
			return
		## (the rival keeps enough life to live on, and doesn't pay for what everyone gets)
		var auto := clampi(int(float(most - 10) / 3.0), 0, 5) if what == "LIFE" else (most if pid == entry.controller_id or str(entry.effects.slice(entry.cursor).map(
			func(f: Variant) -> String: return str((f as AbilityEffect).params))).contains("PAID_BY") else 0)
		paid[pid] = int(ans.value) if ans.s == "picked" else auto
		sum += int(paid[pid])
	for who in paid:
		var n := int(paid[who])
		if n <= 0:
			continue
		if what == "LIFE":
			engine.pay_life(int(who), n)
		else:
			engine.pay_now(int(who), ManaCost.parse("{%d}" % n if what == "MANA" else what.repeat(n)))
	entry.ctx["picked_number"] = sum
	entry.ctx["paid_by"] = paid
	entry.choices[link] = sum > 0


## "Each player chooses a number of lands they control equal to the number of lands controlled by the player who controls the fewest, then sacrifices
## the rest. Players discard cards and sacrifice creatures the same way." One part after the other; within a part everyone chooses first.
static func _balance(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var parts: Array = fx.params.get("parts", [])
	var key := "balance_%d" % entry.cursor
	for k in range(int(entry.ctx.get(key, 0)), parts.size()):
		var part: Dictionary = parts[k]
		var in_hand := str(part["zone"]) == "HAND"
		var has := {}
		var low := 1000000
		for raw in _by_turn(engine, ex._players_for(engine, entry, "EACH_PLAYER")):
			var ids: Array = []
			if in_hand:
				ids = Array(engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, int(raw)).object_ids).duplicate()
			else:
				var q: Dictionary = (part["query"] as Dictionary).duplicate()
				q["controller_id"] = int(raw)
				ids = ex._each(engine, entry, source, q).map(func(o: GameObject) -> int: return o.object_id)
			has[int(raw)] = ids
			low = mini(low, ids.size())
		var gone := {}
		for pid in has:
			var open: Array = has[pid]
			var many := open.size() - low
			var given: Array = []
			while given.size() < many:
				var left := open.filter(func(id: Variant) -> bool: return not given.has(id))
				var ans := ex._ask(engine, entry, int(pid), "%s_%d_%d_%d" % [key, k, pid, given.size()], "%s (%d of %d)." % [
					"Discard a card" if in_hand else "Sacrifice a %s you control" % str(part.get("noun", "permanent")), given.size() + 1, many],
					left.map(func(id: Variant) -> Dictionary: return ex._card_option(engine, int(id))))
				if ans.s == "paused":
					return
				var worst: Array = left.duplicate()
				worst.sort_custom(func(a: Variant, b: Variant) -> bool: return _worth(engine, int(a)) < _worth(engine, int(b)))
				given.append(int(ans.value) if ans.s == "picked" else int(worst[0]))
			gone[pid] = given
		for pid2 in gone:
			for id2 in gone[pid2]:
				if in_hand:
					engine.discard_card(int(pid2), int(id2))
				else:
					engine.state.zones.sacrifice(int(id2))
		entry.ctx[key] = k + 1


static func _worth(engine: RulesEngine, id: int) -> int:
	var o: GameObject = engine.state.objects.get(id)
	var d := o.definition as CardDefinition if o != null and o.definition is CardDefinition else null
	return (d.cmc if d != null else 0) + (engine.power_of(o) if o != null and o.zone == BATTLEFIELD else 0)


static func _by_turn(engine: RulesEngine, seats: Array) -> Array:
	var count := engine.state.players.size()
	var out := seats.duplicate()
	out.sort_custom(func(a: int, b: int) -> bool:
		return posmod(a - engine.state.active_player_id, count) < posmod(b - engine.state.active_player_id, count))
	return out


static func _again(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var loops := not fx.params.has("n")
	var times := 1 if loops else clampi(ex._value(engine, entry, source, fx.params["n"]), 0, 100)
	## (something that would go on forever stops here)
	entry.ctx["again"] = int(entry.ctx.get("again", 0)) + 1
	if int(entry.ctx["again"]) > 200:
		return
	var list: Array = entry.effects.slice(0, entry.cursor + 1)
	for _i in times:
		var its := DiceEffects._copies(fx, fx.params["do"])
		var forget: Array = []
		for f in its:
			for key in ["link", "did_link"]:
				if (f as AbilityEffect).params.has(key):
					forget.append(str((f as AbilityEffect).params[key]))
			## ("If two cards that share a color were milled this way, repeat this process.": only those of this time)
			if (f as AbilityEffect).params.has("tally"):
				forget.append("tally:" + str((f as AbilityEffect).params["tally"]))
		list.append(AbilityExecutor.MoreEffects.scope(entry.targets, entry.target_slots, forget))
		list.append_array(its)
		if loops:
			list.append(fx)
	list.append_array(entry.effects.slice(entry.cursor + 1))
	entry.effects = list


## "Exchange your graveyard and library" (CR 701.12): every card goes to the other zone at once.
static func _swap(engine: RulesEngine, entry: StackEntry, with: String) -> void:
	var pid := entry.controller_id
	if with == "HAND_GRAVEYARD":
		var held: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, pid).object_ids.duplicate()
		var dead: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, pid).object_ids.duplicate()
		for h in held:
			engine.state.zones.move(int(h), EngineEnums.ZoneId.GRAVEYARD, pid)
		for g in dead:
			engine.state.zones.move(int(g), EngineEnums.ZoneId.HAND, pid)
		return
	var other: int = EngineEnums.ZoneId.HAND if with == "HAND" else EngineEnums.ZoneId.GRAVEYARD
	var lib: Array = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid).object_ids.duplicate()
	var rest: Array = engine.state.zones.get_zone(other, pid).object_ids.duplicate()
	for id in rest:
		engine.state.zones.move(int(id), EngineEnums.ZoneId.LIBRARY, pid)
	for id2 in lib:
		engine.state.zones.move(int(id2), other, pid)
