extends RefCounted
## Draws that are something else instead, or that can't happen (CR 614.11, 121), from the lines DrawWords reads. Every card drawn is asked here
## (RulesEngine.draw_card, AbilityExecutor._draw_cards).
##   static draw_limit {who, n}: "Each opponent can't draw more than one card each turn." (0: can't draw at all); not a replacement
##   static draw_rule {who: YOU | EACH | FOES, but_first?: not the first draw of their own draw step, no_hand?, no_library?, once_each_turn?,
##       may?, pile?: it's about ~'s exiled pile, in_step?: only during their draw step, and one of  n: draw that many | plus: that many more, once for the whole draw | skip (you_draw?: the source's controller draws) |
##       min + each: "If an opponent would draw two or more cards, instead you and that player each draw a card" | do: an ability}
##   effect DRAW_RULE {rule, who, once}: the same for this turn (GameState.draw_rules), "The next time you would draw a card this turn, ..."
## An event is changed by each of them once (CR 614.5): `used` holds the keys of the ones that had their say. What needs a choice is done by
## the draw effect itself: its ctx.inner is the entry of what happens instead, and the answers go there (RulesEngine._submit_decision).
## No class_name: preload it (DrawRules).

const RuleWords = preload("res://engine/cards/rule_words.gd")
const CARD_KINDS := ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"]


static func _is_for(by: int, who: String, pid: int) -> bool:
	return who == "EACH" or (who == "YOU") == (by == pid)


static func cant(st: GameState, pid: int) -> bool:
	for pair in RuleWords.standing(st, "draw_limit"):
		var l: Dictionary = pair[1]["draw_limit"]
		if _is_for((pair[0] as GameObject).controller_id, str(l["who"]), pid) and (st.players[pid] as PlayerState).draws_this_turn >= int(l["n"]):
			return true
	return false


## What changes the next draw of `pid`: {rule, key, by, src_id, made?}, {none: true} when they can't draw, {} when it's an ordinary draw.
## `batch`: how many cards are being drawn at once, 0 when they were looked at together already.
static func about(engine: RulesEngine, pid: int, used: Array = [], batch: int = 1) -> Dictionary:
	var st := engine.state
	if cant(st, pid):
		return {"none": true}
	var found: Array = []
	for made in st.draw_rules:
		if int(made["turn"]) == st.turn_number and int(made["pid"]) == pid and not used.has(made["key"]) and _applies(st, made["rule"], pid, batch):
			found.append({"rule": made["rule"], "key": made["key"], "by": int(made["by"]), "src_id": int(made["src_id"]), "made": made})
	for pair in RuleWords.standing(st, "draw_rule"):
		var src: GameObject = pair[0]
		var rule: Dictionary = pair[1]["draw_rule"]
		var key := "%d:%d" % [src.object_id, str(rule).hash()]
		if used.has(key) or not _is_for(src.controller_id, str(rule["who"]), pid) or not _applies(st, rule, pid, batch):
			continue
		## ("a cycling ability of another nonland card")
		if rule.has("cycled") and (st.cycling_card == null or st.cycling_card.linked_from == src.object_id or not Query._matches(st.cycling_card, src, rule["cycled"])):
			continue
		if bool(rule.get("once_each_turn", false)) and int(src.marks.get("draw_rule_turn", -1)) == st.turn_number:
			continue
		found.append({"rule": rule, "key": key, "by": src.controller_id, "src_id": src.object_id})
	if found.is_empty():
		return {}
	## (the player who would draw picks which one comes first, CR 616.1: their own)
	for f in found:
		if int(f["by"]) == pid:
			return f
	return found[0]


static func _applies(st: GameState, rule: Dictionary, pid: int, batch: int) -> bool:
	var p: PlayerState = st.players[pid]
	if (rule.has("min") or rule.has("plus")) and batch < int(rule.get("min", 1)):
		return false
	if bool(rule.get("in_step", false)) and (st.step != EngineEnums.Step.DRAW or st.active_player_id != pid):
		return false
	if bool(rule.get("but_first", false)) and st.step == EngineEnums.Step.DRAW and st.active_player_id == pid and not p.drew_in_draw_step:
		return false
	if bool(rule.get("no_hand", false)) and not (st.zones.get_zone(EngineEnums.ZoneId.HAND, pid) as Zone).is_empty():
		return false
	return not bool(rule.get("no_library", false)) or (st.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid) as Zone).is_empty()


## Whether it takes an entry on the stack to do it: a question, or effects of its own.
static func needs_entry(hit: Dictionary) -> bool:
	var rule: Dictionary = hit.get("rule", {})
	return rule.has("do") or bool(rule.get("may", false))


## Whether a bot does it when it may: not for an exiled pile with nothing in it any more.
static func wise(engine: RulesEngine, hit: Dictionary) -> bool:
	var src: GameObject = engine.state.objects.get(int(hit["src_id"]))
	return not bool((hit["rule"] as Dictionary).get("pile", false)) or (src != null and not (src.marks.get("pile", []) as Array).is_empty())


static func spend(st: GameState, hit: Dictionary) -> void:
	if hit.has("made"):
		if bool((hit["made"] as Dictionary).get("once", false)):
			st.draw_rules.erase(hit["made"])
	elif bool((hit["rule"] as Dictionary).get("once_each_turn", false)):
		(st.objects[int(hit["src_id"])] as GameObject).marks["draw_rule_turn"] = st.turn_number


## One card, or what comes instead. The card drawn (the first of them), null when none was, or when it still has to be decided.
static func draw(engine: RulesEngine, pid: int, hit: Dictionary, used: Array) -> GameObject:
	var st := engine.state
	if hit.has("none"):
		st.log.append(EngineEnums.EventType.NOTE, pid, {"text": "%s can't draw a card." % st.players[pid].name})
		return null
	if needs_entry(hit):
		var fx := AbilityEffect.new()
		fx.kind = &"DRAW"
		fx.params = {"n": 1, "who": "CONTROLLER"}
		engine.put_synthetic(null, pid, [fx], {"draw_used": used})
		return null
	spend(st, hit)
	var rule: Dictionary = hit["rule"]
	var seen := used + [hit["key"]]
	if bool(rule.get("skip", false)):
		if bool(rule.get("you_draw", false)):
			engine.draw_card(int(hit["by"]), seen)
		return null
	var first: GameObject = null
	for _i in int(rule.get("n", 1 + int(rule.get("plus", 0)))):
		var c := engine.draw_card(pid, seen)
		if first == null:
			first = c
	return first


## "you draw that many cards plus one instead", "instead you and that player each draw a card": looked at once for the whole draw. The number
## of cards they still draw; `used` gets the keys.
static func whole(engine: RulesEngine, pid: int, n: int, used: Array) -> int:
	for _i in 8:
		var hit := {}
		if cant(engine.state, pid):
			break
		for pair in RuleWords.standing(engine.state, "draw_rule"):
			var rule: Dictionary = pair[1]["draw_rule"]
			var key := "%d:%d" % [(pair[0] as GameObject).object_id, str(rule).hash()]
			if (rule.has("plus") or rule.has("min")) and not used.has(key) and _is_for((pair[0] as GameObject).controller_id, str(rule["who"]), pid) \
					and _applies(engine.state, rule, pid, n):
				hit = {"rule": rule, "key": key, "by": (pair[0] as GameObject).controller_id}
				break
		if hit.is_empty():
			break
		used.append(hit["key"])
		if (hit["rule"] as Dictionary).has("plus"):
			n += int(hit["rule"]["plus"])
		else:
			n = int(hit["rule"]["each"])
			for _j in n:
				engine.draw_card(int(hit["by"]), used)
	return n


## The entry of what happens instead of the draw, done inside `outer`.
static func entry_for(engine: RulesEngine, outer: StackEntry, pid: int, hit: Dictionary, used: Array) -> StackEntry:
	var made: Dictionary = hit.get("made", {})
	var load := IrLoader.new()
	var abs: Array = load.from_dict({"abilities": [hit["rule"]["do"]]})
	var e := StackEntry.new()
	e.stack_id = outer.stack_id
	e.kind = StackEntry.Kind.TRIGGERED
	e.source_id = int(hit["src_id"])
	e.controller_id = int(hit["by"])
	e.effects = (abs[0] as Ability).effects.duplicate() if not abs.is_empty() else []
	e.targets = (made.get("targets", []) as Array).duplicate()
	e.ctx = (made.get("ctx", {}) as Dictionary).duplicate(true)
	e.ctx.merge({"player_id": pid, "draw_used": used + [hit["key"]], "targets_checked": true}, true)
	if engine.state.cycling_card != null:
		e.ctx["uncast_types"] = CARD_KINDS.filter(func(k: String) -> bool: return Query._matches(engine.state.cycling_card, null, {"type": k}))
	return e


## DRAW_RULE {rule, who, once}
static func make(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	for pid in ex._players_for(engine, entry, str(p.get("who", "CONTROLLER"))):
		engine.state.draw_rules.append({"rule": p["rule"], "pid": int(pid), "by": entry.controller_id, "src_id": entry.source_id, "turn": engine.state.turn_number,
			"once": bool(p.get("once", false)), "key": "made:%d:%d" % [entry.stack_id, engine.state.draw_rules.size()], "targets": entry.targets.duplicate(),
			"ctx": entry.ctx.duplicate(true)})
