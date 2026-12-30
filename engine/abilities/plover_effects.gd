extends "res://engine/abilities/doing.gd"
## What PloverWords reads (engine/cards/plover_words.gd). Asked by TernEffects after its own.
##
## Effects:
##   TO_LOWEST       the player with the lowest life total gains control of ~; you choose among those tied
##   MAGICITE        one of the creature cards just exiled: a token copy of it that's an artifact and nothing else
##   MONEY           for each vote for money you gain control of a permanent its voter owns
##   SUSPEND_EACH    the nonland cards just exiled get as many time counters as their mana value, and suspend
##   CREW_BACK       a creature card used to craft ~ comes back under your control, tapped and attacking
##   OTHERS_OUT      all tokens made with ~ except the newest are exiled
##   STITCH          {n, query}: up to n of the cards just milled are exiled
##   TWIN_FOR        {target}: that player creates a copy of the token that entered; you draw a card when it's an opponent
##   CONCIERGE       {target, n}: ~ is suspended from your graveyard, and if so that creature along with it
##   CLOAK           {target, creature}: a nonland card of that player's hand, or the creature, is exiled until ~ leaves the battlefield
##   COPY_CAST       {target}: a copy of the spell that player cast last
##   LEND_ACT        {target, text}: it has that activated ability this turn, and only you may activate it
##   TOP_GUESS       {hurt}: the top card goes to the hand when it has the named name, else to the graveyard (and it hurts)
##   EXILE_DOWN      {target, query}: you may put such a card of that player's from exile into their graveyard
##   RISEN           {target, spec}: if that creature died, a token with the power and toughness it had
##   SECONDS         {mv, slots}: one of those targeted cards may go onto the battlefield
##   ONE_HOME        you may return one of the creatures that dealt the damage to its owner's hand; then loyalty abilities of ~ twice this turn
##   HALF_JELLY      a token copy of what died, with half as many +1/+1 counters on it
##   SHEPHERD        {target, query}: that card to your hand, or onto the battlefield if what entered is like that
##   IGNORED         ~'s rule doesn't count for the one who activated this until end of turn (condition `ignored`)
##   SUCCESSION      left or right: each player chooses a creature of the next player that way, then everybody gains control of theirs
##   LEFT_PICKS      each player chooses an artifact, a creature and a land of the player to their left; all of those are destroyed
##   SWAP_ARMIES     {target}: you and that player gain control of all creatures the other controls until end of turn; they gain haste
##   STARLIGHT       your creatures in an order you choose: each gets +1/+1 for every one before it
##   JAR, JAR_BACK   each player exiles their hand face down and draws seven cards / gets those cards back
##   AUCTION         everybody in turn takes one of the cards just exiled, tapped, until none is left
##   LIKE_THEIRS     {target}: for each tapped nonland permanent of that player's, a card with its name from their library, under your control
##   ECHOES          {target}: that player's graveyard is exiled but for basic lands, and every card with those names from the library
##   BORROWED_SIZE   {step}: at the beginning of that step the counters just put on creatures come off again
##   UNMIRE          {name, by}: all such counters off a land the permanent `by` put them on, each land once
##   TOMB            {name}: that at the beginning of each of your upkeeps for the rest of the game, about ~'s own counters
##
## Amounts: GAP {target, of} (how much that player is ahead of you), SEATS_HIT (players the damage was dealt to), OUTDID {mine, theirs} (1 when
## the best card of the first tally is at least as good as the second's), GONE_POWER (the power of what was exiled, as it last was),
## SEATS_DID (opponents who said yes), RICHER_FOE (1 when the attacked opponent has more life than another one of yours), SPELL_POWER.
## No class_name: preload it (TernEffects.PloverEffects).

const HeronEffects := preload("res://engine/abilities/heron_effects.gd")

const KINDS := ["TO_LOWEST", "MAGICITE", "MONEY", "SUSPEND_EACH", "CREW_BACK", "OTHERS_OUT", "STITCH", "TWIN_FOR", "CONCIERGE", "CLOAK", "COPY_CAST", "LEND_ACT", "TOP_GUESS",
	"EXILE_DOWN", "RISEN", "SECONDS", "ONE_HOME", "HALF_JELLY", "SHEPHERD", "IGNORED", "SUCCESSION", "LEFT_PICKS", "SWAP_ARMIES", "STARLIGHT", "JAR", "JAR_BACK", "AUCTION",
	"LIKE_THEIRS", "ECHOES", "BORROWED_SIZE", "UNMIRE", "TOMB"]


static func handles(kind: String) -> bool:
	return kind in KINDS or HeronEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if HeronEffects.handles(str(fx.kind)):
		HeronEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"TO_LOWEST":
			var me := ex._own(engine, entry)
			if me == null or me.zone != BF:
				return
			var alive := _seats(engine, pid)
			var low: int = alive.map(func(s: int) -> int: return st.players[s].life).min()
			var tied := alive.filter(func(s: int) -> bool: return st.players[s].life == low)
			var to := int(tied[0])
			if tied.size() > 1:
				var ans := ex._ask(engine, entry, pid, "lowest_%d" % entry.cursor, "Who gains control of %s? They're tied for the lowest life total." % ex._name_of(engine, me.object_id),
					tied.map(func(s: int) -> Dictionary: return {"value": s, "label": st.players[s].name, "detail": "%d life" % low}), false)
				if ans.s == "paused":
					return
				if ans.s == "picked":
					to = int(ans.value)
			AbilityExecutor.Holding.give(engine, entry, me, to)
		"MAGICITE":
			var beasts := _exiled_now(ex, engine, entry).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"}))
			var model: Variant = _pick(ex, engine, entry, pid, "magicite_%d" % entry.cursor, "Create a token copy of which card? It's an artifact and nothing else.", beasts, true, _dearest(beasts))
			if model is GameObject:
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "ID_%d" % (model as GameObject).object_id, "count": 1, "except": {"only_types": ["Artifact"]}})
		"MONEY":
			var got: Array = []
			var voted: Dictionary = entry.ctx.get("voted", {})
			for voter in voted:
				for k in (voted[voter] as Array).size():
					if str(voted[voter][k]).to_lower() != "money":
						continue
					var theirs := _bf(engine).filter(func(o: GameObject) -> bool: return o.owner_id == int(voter) and not got.has(o))
					var new_ones := theirs.filter(func(o: GameObject) -> bool: return o.controller_id != pid)
					var one: Variant = _pick(ex, engine, entry, pid, "money_%s_%d" % [str(voter), k], "Gain control of which permanent %s owns?" % st.players[int(voter)].name, theirs, false,
						_best(engine, new_ones if not new_ones.is_empty() else theirs))
					if one is String:
						return
					if one != null:
						got.append(one)
			for o in got:
				AbilityExecutor.Holding.give(engine, entry, o, pid)
		"SUSPEND_EACH":
			for o in _exiled_now(ex, engine, entry):
				var cost := RulesEngine.mana_value(o)
				## (no counters on a card that costs nothing: it isn't suspended then, CR 702.62b)
				if cost > 0 and not engine._is_land(o):
					_suspend(o, cost)
		"SUCCESSION":
			_succession(ex, engine, entry)
		"LEFT_PICKS":
			_left_picks(ex, engine, entry, source)
		"STARLIGHT":
			_starlight(ex, engine, entry, source)
		"AUCTION":
			_auction(ex, engine, entry)
		"LIKE_THEIRS":
			_like_theirs(ex, engine, entry, p)
		"ECHOES":
			_echoes(engine, entry, p)
		"SWAP_ARMIES":
			var rival := _seat(entry, p)
			if rival < 0:
				return
			var ours := _creatures(engine, pid)
			var theirs_now := _creatures(engine, rival)
			for o in ours:
				AbilityExecutor.Holding.give(engine, entry, o, rival, "END_OF_TURN")
			for o in theirs_now:
				AbilityExecutor.Holding.give(engine, entry, o, pid, "END_OF_TURN")
			_do(ex, engine, entry, source, "PUMP", {"each": {"ids": _ids(ours + theirs_now)}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"})
		"JAR":
			var kept := {}
			for s in _seats(engine, pid):
				kept[s] = []
				for c in _in(engine, HAND, s):
					var out: GameObject = st.zones.move((c as GameObject).object_id, EX, (c as GameObject).owner_id)
					if out != null and out.zone == EX:
						out.face_down = true
						out.marks["looker"] = -1
						(kept[s] as Array).append(out.object_id)
			entry.ctx["jar"] = kept
			_do(ex, engine, entry, source, "DRAW", {"n": 7, "who": "EACH_PLAYER"})
		"JAR_BACK":
			var jar: Dictionary = entry.ctx.get("jar", {})
			for s in jar:
				for id in jar[s]:
					var inside: GameObject = st.objects.get(int(id))
					if inside != null and inside.zone == EX:
						inside.face_down = false
						st.zones.move(inside.object_id, HAND, inside.owner_id)
		"BORROWED_SIZE":
			for row in st.counters_this_turn.filter(func(r: Dictionary) -> bool: return int(r["entry"]) == entry.stack_id):
				var off := AbilityEffect.new()
				off.kind = &"REMOVE_COUNTERS"
				off.params = {"each": {"ids": [int(row["obj"])]}, "name": str(row["name"]), "n": int(row["n"])}
				st.delayed.append({"step": str(p["step"]), "whose": "ANY", "turn": st.turn_number, "step_index": int(st.step), "controller": pid, "object_id": entry.source_id,
					"effects": [off], "ctx": {}, "targets": [], "choices": {}})
		"TOMB":
			_do(ex, engine, entry, source, "WATCH", {"until": "EVER", "text": "At the beginning of your upkeep, all %s counters laid with @%d leave a land of your choice." % [str(p["name"]),
				int(entry.ctx.get("object_id", entry.source_id))]})
		"UNMIRE":
			var by := int(p["by"])
			var wet := _bf(engine).filter(func(o: GameObject) -> bool: return engine._is_land(o) and (o.marks.get("laid_by", {}) as Dictionary).has(by))
			var one: Variant = _pick(ex, engine, entry, pid, "unmire_%d" % entry.cursor, "Remove all %s counters from which land?" % str(p["name"]), wet, false)
			if one is GameObject:
				((one as GameObject).marks["laid_by"] as Dictionary).erase(by)
				_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"each": {"ids": [(one as GameObject).object_id]}, "name": str(p["name"]), "all": true})
		"CREW_BACK":
			var used: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH").filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"}))
			var one: Variant = _pick(ex, engine, entry, pid, "crew_%d" % entry.cursor, "Put which card onto the battlefield, tapped and attacking?", used, true, _dearest(used))
			if one is GameObject:
				var back: GameObject = st.zones.move((one as GameObject).object_id, BF, pid)
				if back != null and back.zone == BF:
					engine.land_tapped(back)
					entry.ctx["last_moved"] = back.object_id
					_do(ex, engine, entry, source, "JOIN_ATTACK", {})
		"OTHERS_OUT":
			var fresh: Array = entry.ctx.get("created_ids", [])
			for o in _bf(engine).filter(func(t: GameObject) -> bool: return t.is_token and int(t.marks.get("made_by", 0)) == entry.source_id and not fresh.has(t.object_id)):
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		"STITCH":
			var there := Array(entry.ctx.get("milled", [])).map(func(id: Variant) -> Variant: return st.objects.get(int(id))).filter(func(o: Variant) -> bool:
				return o is GameObject and (o as GameObject).zone == GY and _like(o, source, p["query"]))
			there.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
			var most := ex._value(engine, entry, source, p["n"])
			var out: Variant = _pick_many(ex, engine, entry, pid, "stitch_%d" % entry.cursor, "Exile which card that was milled?", there, most)
			if out == null:
				return
			for o in out:
				var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if gone != null:
					entry.ctx["last_moved"] = gone.object_id
		"TWIN_FOR":
			var seat := _seat(entry, p)
			var had: int = (entry.ctx.get("created_ids", []) as Array).size()
			if seat < 0:
				return
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "TRIGGER_OBJECT", "count": 1, "for": "TARGET_PLAYER_%d" % int(p["target"])})
			if seat != pid and (entry.ctx.get("created_ids", []) as Array).size() > had:
				_do(ex, engine, entry, source, "DRAW", {"n": 1})
		"CONCIERGE":
			var card: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
			if card == null or card.zone != GY:
				return
			var ans := ex._ask_yes_no(engine, entry, pid, "concierge_%d" % entry.cursor, "Exile %s with %d time counters on it?" % [ex._name_of(engine, card.object_id), int(p["n"])])
			if ans.s == "paused" or (ans.s == "picked" and not bool(ans.value)) or ans.s == "declined":
				return
			var kept: GameObject = st.zones.move(card.object_id, EX, card.owner_id)
			if kept == null or kept.zone != EX:
				return
			_suspend(kept, int(p["n"]))
			var guest := _target(engine, entry, p)
			if guest != null and guest.zone == BF:
				var off: GameObject = st.zones.move(guest.object_id, EX, guest.owner_id)
				if off != null and off.zone == EX:
					_suspend(off, int(p["n"]))
		"CLOAK":
			var foe := _seat(entry, p)
			var open: Array = []
			if foe >= 0:
				var hand := _in(engine, HAND, foe)
				_tell(engine, foe, "%s reveals their hand: %s." % [st.players[foe].name, _named(ex, engine, hand)])
				open = hand.filter(func(o: GameObject) -> bool: return not engine._is_land(o))
			var prey := _target(engine, entry, p, "creature")
			if prey != null and prey.zone == BF:
				open.push_front(prey)
			var taken: Variant = _pick(ex, engine, entry, pid, "cloak_%d" % entry.cursor, "Exile which card or creature until %s leaves the battlefield?" % ex._name_of(engine, entry.source_id),
				open, true, prey if prey != null and prey.zone == BF else _dearest(open))
			if taken is GameObject:
				AbilityExecutor.SearchEffects._exile(ex, engine, entry, (taken as GameObject).owner_id, taken, {"until_leaves": true})
		"COPY_CAST":
			var who := _seat(entry, p)
			var spells: Array = st.players[who].spells_cast if who >= 0 else []
			var e: StackEntry = (st.stack as MagicStack).spell_entry((spells[-1] as GameObject).object_id) if not spells.is_empty() else null
			if e != null:
				_do(ex, engine, entry, source, "COPY_ENTRY", {"of": {"stack_id": e.stack_id}})
		"LEND_ACT":
			_do(ex, engine, entry, source, "PUMP", {"target": int(p["target"]), "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN",
				"grant_text": "%s. Only player %d may activate this ability." % [str(p["text"]).trim_suffix("."), pid]})
		"TOP_GUESS":
			var pile := _in(engine, LIB, pid)
			if pile.is_empty():
				return
			var top: GameObject = pile[0]
			var name := (top.definition as CardDefinition).name
			var said := str(entry.ctx.get("named", ""))
			var right: bool = said != "" and (name == said or name.split(" // ").has(said))
			_tell(engine, pid, "%s reveals %s." % [st.players[pid].name, name])
			st.zones.move(top.object_id, HAND if right else GY, pid)
			if not right and int(p["hurt"]) > 0:
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": int(p["hurt"]), "who": "CONTROLLER"})
		"EXILE_DOWN":
			var owner := _seat(entry, p)
			var held := _in(engine, EX, owner).filter(func(o: GameObject) -> bool: return not o.face_down and not o.spell_copy and _like(o, o, p["query"])) if owner >= 0 else []
			var one: Variant = _pick(ex, engine, entry, pid, "down_%d" % entry.cursor, "Put which card from exile into its owner's graveyard?", held, true, _dearest(held))
			if one is GameObject:
				st.zones.move((one as GameObject).object_id, GY, owner)
		"RISEN":
			var tid := int(entry.targets[int(p["target"])])
			if not st.deaths_this_turn.any(func(row: Dictionary) -> bool: return (row["obj"] as GameObject).object_id == tid):
				return
			var was: Dictionary = (engine.as_it_left(tid) as Dictionary).get("lki", {})
			var spec: Dictionary = (p["spec"] as Dictionary).duplicate(true)
			spec["p"] = str(maxi(0, int(was.get("power", 0))))
			spec["t"] = str(maxi(0, int(was.get("toughness", 0))))
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"spec": spec, "count": 1})
		"SECONDS":
			var cards: Array = (p["slots"] as Array).map(func(i: Variant) -> Variant: return st.objects.get(int(entry.targets[int(i)])) if int(i) < entry.targets.size() else null).filter(
				func(o: Variant) -> bool: return o is GameObject and (o as GameObject).zone == GY and RulesEngine.mana_value(o) <= int(p["mv"]))
			var one: Variant = _pick(ex, engine, entry, pid, "seconds_%d" % entry.cursor, "Put one of them onto the battlefield instead of into your hand?", cards, true, _dearest(cards))
			if one is GameObject:
				st.zones.move((one as GameObject).object_id, BF, pid)
		"ONE_HOME":
			var hitters := Array(entry.ctx.get("object_ids", [])).map(func(id: Variant) -> Variant: return st.objects.get(int(id))).filter(func(o: Variant) -> bool:
				return o is GameObject and (o as GameObject).zone == BF)
			## (a bot has no use for the second loyalty ability that's worth a creature)
			if hitters.is_empty() or not engine.interactive_seats.has(pid):
				return
			if bool(p.get("only", false)):
				var back: Variant = _pick(ex, engine, entry, pid, "home_%d" % entry.cursor, "Return which creature to its owner's hand?", hitters, true)
				if back is GameObject:
					st.zones.move((back as GameObject).object_id, HAND, (back as GameObject).owner_id)
				return
			var one: Variant = _pick(ex, engine, entry, pid, "home_%d" % entry.cursor, "Return which creature to its owner's hand, to activate loyalty abilities of %s twice this turn?" % ex._name_of(engine, entry.source_id), hitters, true)
			if one is GameObject:
				var walker := ex._own(engine, entry)
				if walker != null:
					walker.marks["loyalty_twice"] = st.turn_number
				st.zones.move((one as GameObject).object_id, HAND, (one as GameObject).owner_id)
		"HALF_JELLY":
			var before := Array(entry.ctx.get("created_ids", [])).duplicate()
			var half: int = int((entry.ctx.get("counters", {}) as Dictionary).get("+1/+1", 0)) / 2
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "TRIGGER_OBJECT", "count": 1})
			for id in entry.ctx.get("created_ids", []):
				if not before.has(id) and st.objects.get(int(id)) is GameObject:
					engine.add_counters(st.objects[int(id)], "+1/+1", half, pid)
		"SHEPHERD":
			var card := _target(engine, entry, p)
			var land: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if land == null:
				land = (engine.as_it_left(int(entry.ctx.get("object_id", 0))) as Dictionary).get("old")
			if card == null or card.zone != GY:
				return
			var ways := [{"value": HAND, "label": "Return it to your hand", "detail": ""}]
			if land != null and _like(land, land, p["query"]):
				ways.push_front({"value": BF, "label": "Return it to the battlefield", "detail": ""})
			var ans := ex._ask(engine, entry, pid, "shepherd_%d" % entry.cursor, "Return %s from your graveyard?" % ex._name_of(engine, card.object_id), ways, true)
			if ans.s == "paused" or ans.s == "declined":
				return
			var to_zone := int(ans.value) if ans.s == "picked" else int(ways[0]["value"])
			var back: GameObject = st.zones.move(card.object_id, to_zone, card.owner_id)
			if back != null:
				entry.ctx["last_moved"] = back.object_id
		"IGNORED":
			var rule := ex._own(engine, entry)
			if rule != null:
				rule.marks["ignored"] = {"seat": pid, "turn": st.turn_number}


## Order of Succession: every choice is made before anybody gains control of anything.
static func _succession(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var round_of := _seats(engine, entry.controller_id)
	if round_of.size() < 2:
		return
	if round_of.size() > 2:
		var way := ex._ask(engine, entry, entry.controller_id, "succession_way", "Choose left or right", [{"value": 1, "label": "Left", "detail": "In turn order"},
			{"value": 2, "label": "Right", "detail": "Against turn order"}], false)
		if way.s == "paused":
			return
		if way.s == "picked" and int(way.value) == 2:
			var rest := round_of.slice(1)
			rest.reverse()
			round_of = [entry.controller_id] + rest
	var got := {}
	for i in round_of.size():
		var from := int(round_of[(i + 1) % round_of.size()])
		var there := _creatures(engine, from)
		var one: Variant = _pick(ex, engine, entry, int(round_of[i]), "succession_%d" % i, "Which creature of %s's do you gain control of?" % engine.state.players[from].name,
			there, false, _best(engine, there))
		if one is String:
			return
		if one != null:
			got[int(round_of[i])] = one
	for who in got:
		AbilityExecutor.Holding.give(engine, entry, got[who], int(who))


static func _left_picks(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var round_of := _seats(engine, entry.controller_id)
	var gone: Array = []
	for i in round_of.size():
		var from := int(round_of[(i + 1) % round_of.size()])
		if from == int(round_of[i]):
			return
		for kind in ["artifact", "creature", "land"]:
			var there := _of(engine, from).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": kind}))
			var one: Variant = _pick(ex, engine, entry, int(round_of[i]), "left_%d_%s" % [i, kind], "Which %s of %s's do you choose? It will be destroyed." % [kind, engine.state.players[from].name],
				there, false, _best(engine, there.filter(func(o: GameObject) -> bool: return not gone.has(o))))
			if one is String:
				return
			if one != null and not gone.has(one):
				gone.append(one)
	_do(ex, engine, entry, source, "DESTROY_ALL", {"query": {"ids": _ids(gone)}})


static func _starlight(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var left := _creatures(engine, entry.controller_id)
	## (a bot keeps the ones that can attack, the biggest last)
	left.sort_custom(func(a: GameObject, b: GameObject) -> bool:
		var ready := engine._legal_attacker_ids(entry.controller_id)
		return engine.power_of(a) + (100 if ready.has(a.object_id) else 0) < engine.power_of(b) + (100 if ready.has(b.object_id) else 0))
	var row: Array = []
	while left.size() > 1:
		var one: Variant = _pick(ex, engine, entry, entry.controller_id, "starlight_%d" % row.size(),
			"Which creature is next? It gets +%d/+%d, the one after it more. (Skip: the rest in any order)" % [row.size(), row.size()], left, true)
		if one is String:
			return
		if one == null:
			break
		row.append(one)
		left.erase(one)
	row.append_array(left)
	for i in range(1, row.size()):
		_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [(row[i] as GameObject).object_id]}, "power": i, "toughness": i, "keywords": [], "duration": "END_OF_TURN"})


static func _auction(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var st := engine.state
	if not entry.ctx.has("auction"):
		entry.ctx["auction"] = _ids(_exiled_now(ex, engine, entry))
		entry.ctx["auction_turn"] = 0
	var round_of := _seats(engine, entry.controller_id)
	while true:
		var left: Array = Array(entry.ctx["auction"]).map(func(id: Variant) -> Variant: return st.objects.get(int(id))).filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == EX)
		if left.is_empty() or round_of.is_empty():
			break
		var turn := int(entry.ctx["auction_turn"])
		var who := int(round_of[turn % round_of.size()])
		var one: Variant = left[0] if left.size() == 1 else _pick(ex, engine, entry, who, "auction_%d" % turn, "Put which card onto the battlefield tapped under your control? (%d left)" % left.size(), left, false, _dearest(left))
		if one is String:
			return
		var card: GameObject = one if one is GameObject else left[0]
		## (a card that can't enter has been chosen all the same)
		entry.ctx["auction"] = Array(entry.ctx["auction"]).filter(func(id: Variant) -> bool: return int(id) != card.object_id)
		entry.ctx["auction_turn"] = turn + 1
		var here: GameObject = st.zones.move(card.object_id, BF, who)
		if here != null and here.zone == BF:
			engine.land_tapped(here)


static func _like_theirs(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var foe := _seat(entry, p)
	if foe < 0 or AbilityExecutor.SearchEffects.cant(engine, entry.controller_id):
		return
	var found: Array = []
	var k := 0
	for o in _of(engine, foe).filter(func(t: GameObject) -> bool: return t.tapped and not engine._is_land(t)):
		var name := Query.called(o)
		var same := _in(engine, LIB, foe).filter(func(c: GameObject) -> bool: return name != "" and Query.called(c) == name and not found.has(c))
		var one: Variant = _pick(ex, engine, entry, entry.controller_id, "like_theirs_%d" % k, "Take which %s from the library?" % name, same, true)
		k += 1
		if one is String:
			return
		if one != null:
			found.append(one)
	engine.searched(entry.controller_id, foe)
	for c in found:
		engine.state.zones.move((c as GameObject).object_id, BF, entry.controller_id)
	engine.shuffle_library(foe)


static func _echoes(engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var who := _seat(entry, p)
	if who < 0:
		return
	var names := {}
	for o in _in(engine, GY, who):
		if _like(o, o, {"basic_land": true}):
			continue
		var name := Query.called(o)
		var gone: GameObject = engine.state.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		if gone != null and gone.zone == EX and name != "":
			names[name] = true
	if AbilityExecutor.SearchEffects.cant(engine, entry.controller_id):
		return
	engine.searched(entry.controller_id, who)
	for c in _in(engine, LIB, who):
		if names.has(Query.called(c)):
			engine.state.zones.move((c as GameObject).object_id, EX, (c as GameObject).owner_id)
	engine.shuffle_library(who)


## The cards the effect before it exiled, still there.
static func _exiled_now(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> Array:
	return AbilityExecutor.PlayEffects._cards(ex, engine, entry, "IT")


## (CR 702.62b: suspended is a card in exile that has suspend and a time counter)
static func _suspend(o: GameObject, n: int) -> void:
	o.counters["time"] = int(o.counters.get("time", 0)) + n
	o.cast_mode = "suspend"


static func _dearest(list: Array) -> GameObject:
	var out: GameObject = null
	for o in list:
		if out == null or RulesEngine.mana_value(o) > RulesEngine.mana_value(out):
			out = o
	return out


## What only an event can answer (a trigger's `only_when`), true for everything else.
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## "a player who controls more lands than you"
	if how.has("richer"):
		return source != null and AbilityExecutor.EdgeEffects.ahead(engine, int(ctx.get("player_id", source.controller_id)), source.controller_id, str(how["richer"])) > 0
	if how.has("richer_foe"):
		return source != null and _richer(engine, int(ctx.get("defender", -1)), source.controller_id)
	## "enter ... without being played"
	if how.has("unplayed"):
		return not engine.state.playing_land
	return HeronEffects.lets(engine, source, how, ctx)


## Whether that opponent of `me` has more life than another one.
static func _richer(engine: RulesEngine, foe: int, me: int) -> bool:
	return foe >= 0 and foe != me and _seats(engine, me).any(func(s: int) -> bool: return s != me and s != foe and engine.state.players[s].life < engine.state.players[foe].life)


## Amounts PloverWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		"GAP":
			var seat := _seat(entry, d)
			return AbilityExecutor.EdgeEffects.ahead(engine, seat, entry.controller_id, str(d["of"])) if seat >= 0 else 0
		"SEATS_HIT":
			var hit := {}
			for s in entry.ctx.get("player_ids", [entry.ctx.get("player_id", -1)]):
				if int(s) >= 0:
					hit[int(s)] = true
			return hit.size()
		"OUTDID":
			var mine: Array = entry.ctx.get("tally_" + str(d["mine"]), [])
			var theirs: Array = entry.ctx.get("tally_" + str(d["theirs"]), [])
			if mine.is_empty():
				return 0
			var best := func(list: Array) -> int: return list.map(func(o: GameObject) -> int: return RulesEngine.mana_value(o)).max() if not list.is_empty() else -1
			return 1 if int(best.call(mine)) >= int(best.call(theirs)) else 0
		"GONE_POWER":
			## (what the ability before a "when you do" was aimed at, or this one)
			for id in Array(entry.ctx.get("outer_targets", [])) + Array(entry.targets):
				var left: Dictionary = engine.as_it_left(int(id))
				if not left.is_empty() and (left["lki"] as Dictionary).has("power"):
					return maxi(0, int(left["lki"]["power"]))
			return 0
		"SEATS_DID":
			var n := 0
			for key in entry.choices:
				var at := str(key).find("_did_")
				if at > 0 and str(key).substr(at + 5).is_valid_int() and int(str(key).substr(at + 5)) != entry.controller_id and bool(entry.choices[key]):
					n += 1
			return n
		"RICHER_FOE":
			return 1 if _richer(engine, int(entry.ctx.get("defender", -1)), entry.controller_id) else 0
		"SPELL_POWER":
			var spell: GameObject = engine.state.objects.get(int(entry.ctx.get("object_id", 0)))
			if spell == null:
				var was: Dictionary = engine.as_it_left(int(entry.ctx.get("object_id", 0)))
				spell = was.get("old")
			return engine.power_of(spell) if spell != null else 0
	return HeronEffects.value(ex, engine, entry, source, d)
