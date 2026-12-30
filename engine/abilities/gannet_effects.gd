extends "res://engine/abilities/doing.gd"
## Carries out what GannetLines and the last rows of OspreyRows (engine/cards/) say. Effect kinds:
##   EXILE_CHIP      the nonland card just exiled gains an ability its owner may activate as long as it stays exiled: a chip beside the commander
##                   stands for it (marks.about: the card; PlayEffects._cards ABOUT)
##   CONTRACT        the player just hit may discard their hand, draw seven and get a contract counter (PlayerState.contract_by: who gets copies of
##                   their artifacts and creatures when they lose, `lost`)
##   HELPER_DRAWS    the player who helped pay for the spell the trigger saw draws a card (GameState.helpers)
##   ASSIST          assist (CR 702.132a): another player is asked how much of the generic mana they'll pay, then the spell is cast
##   YARDS_MINE      this turn you play cards from the other graveyards as if they were in yours, and nobody else plays from theirs
##                   (GameState.yards_mine, RulesEngine.yard_is and yard_shut)
##   WILD_AIM        the spell or ability the trigger saw gets another target at random, if it has just one
##   BATTLE_OF_MINDS everyone reveals the top card of their library; the one with the greatest mana value may change the targets
##   MASKED          a creature card from hand whose cost the mana spent on {X} could pay is cast face down for nothing; it's turned face up before it
##                   deals or is dealt damage or becomes tapped (mark `masked`, GameObject.unmask)
##   CAMOUFLAGE      this turn creatures block in piles: BLIND_PILES, as the declare blockers step begins (`divide`)
##   MARTYR          this turn its controller may take the damage of any creature: asked before each effect that deals damage (`martyrs_ready`) and
##                   before combat damage (`before_combat_damage`); a shield with `asks` moves it (Shields)
##   RESTART         the game starts again (CR 727) but for the permanent cards exiled with it, which its controller begins with (`restart`, `begin`)
## Static `all_names`: what it's attached to has the name of every nonlegendary creature card (GameState.all_names, Query.goes_by).
## Targets that are only chosen as a spell or ability resolves (a person's trigger, modes): ctx.chaos and ctx.battle wait for them (`late`).
## No class_name: preload it (AvocetEffects.GannetEffects).

const KINDS := ["EXILE_CHIP", "CONTRACT", "HELPER_DRAWS", "ASSIST", "YARDS_MINE", "WILD_AIM", "BATTLE_OF_MINDS", "MASKED", "CAMOUFLAGE", "BLIND_PILES", "MARTYR", "RESTART"]
## The effects that can deal damage to creatures.
const HURTS := ["DEAL_DAMAGE", "DEAL_DAMAGE_EACH", "DAMAGE_ITSELF", "DAMAGE_DIVIDED", "SPLIT_AMONG", "FIGHT", "FIGHT_PAIRS", "POWER_DAMAGE_EACH", "BITE", "THEY_HURT",
	"HIT_BACK", "EACH_HITS", "WILD_HUNT", "COMMANDERS_STRIKE", "OUTER_BITE", "CARD_BITES", "OLD_WOUNDS", "FOES_IN_BLOCK", "INCITE", "HIT_EACH", "HIT_ONE_OF", "BACK_AT",
	"LAND_HITS", "BRAWL", "EACH_OTHER"]
const NOT_ONE := TargetingManager.NO_TARGET


static func handles(kind: String) -> bool:
	return kind in KINDS


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"EXILE_CHIP":
			for o in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "ALL"):
				var card := o as GameObject
				if _is_kind(card, "land") or card.marks.has("chip"):
					continue
				card.marks["chip"] = true
				var says := "Exile a card from your hand: Copy the exiled card this is about. You may cast the copy. Activate only during your turn."
				var chip := PreconEffects._ability_object(engine, card.owner_id, says, "", card)
				(chip.definition as CardDefinition).name = "%s (exiled)" % ex._name_of(engine, card.object_id)
				chip.marks["about"] = card.object_id
				st.emblems.append({"player_id": card.owner_id, "object_id": chip.object_id, "about": card.object_id,
					"text": "%s is in exile. During your turn: exile a card from your hand to copy it; you may cast the copy." % ex._name_of(engine, card.object_id)})
		"CONTRACT":
			var who := int(entry.ctx.get("player_id", -1))
			if who < 0 or st.players[who].lost or st.players[who].contract_by >= 0:
				return
			var ans := ex._ask_yes_no(engine, entry, who, key,
				"Discard your hand, draw seven cards and get a contract counter? When you lose the game, %s then gets a copy of each artifact and creature you controlled." % st.players[pid].name)
			if ans.s == "paused":
				return
			## (a bot with few cards left takes it)
			if not (bool(ans.value) if ans.s == "picked" else (ans.s == "auto" and _in(engine, HAND, who).size() <= 3)):
				return
			st.players[who].contract_by = pid
			for o in _in(engine, HAND, who):
				engine.discard_card(who, (o as GameObject).object_id)
			engine.draw_n(who, 7)
			_tell(engine, who, "%s gets a contract counter." % st.players[who].name)
		"HELPER_DRAWS":
			var helper := int(st.helpers.get(int(entry.ctx.get("object_id", 0)), -1))
			if helper >= 0:
				engine.draw_n(helper, 1)
		"ASSIST":
			_assist(ex, engine, entry, key)
		"YARDS_MINE":
			st.yards_mine[pid] = st.turn_number
		"MASKED":
			_masked(ex, engine, entry, key)
		"CAMOUFLAGE":
			st.camouflage = st.turn_number
		"BLIND_PILES":
			_piles(ex, engine, entry, key)
		"MARTYR":
			st.martyrs.append({"pid": pid, "turn": st.turn_number})
			RulesEngine.Shields._add(engine, entry, source, {}, {"from": {}, "move": {"pid": pid}, "asks": pid}, {"object": {"type": "creature"}}, 0)
		"RESTART":
			st.restart = {"by": pid, "cards": AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH").filter(func(o: GameObject) -> bool:
				return _like(o, o, {"permanent": true}) and not _like(o, o, {"subtype": "Aura"})).map(func(o: GameObject) -> int: return o.object_id)}
		"WILD_AIM":
			var aimed := AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
			if aimed != null and waits(aimed):
				aimed.ctx["chaos"] = true
			elif aimed != null:
				_reselect(ex, engine, aimed)
		"BATTLE_OF_MINDS":
			var fought := AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
			if fought != null and waits(fought):
				fought.ctx["battle"] = int(fought.ctx.get("battle", 0)) + 1
			elif fought != null:
				_battle(ex, engine, entry, fought, source, key)


static func value(_ex: AbilityExecutor, _engine: RulesEngine, _entry: StackEntry, _source: GameObject, _d: Dictionary) -> Variant:
	return null


## Asked with every state-based action check (AvocetEffects.settle).
static func settle(engine: RulesEngine) -> void:
	var st := engine.state
	st.all_names.clear()
	for pair in RulesEngine.RuleWords.standing(st, "all_names"):
		if (pair[0] as GameObject).attached_to != 0:
			st.all_names[(pair[0] as GameObject).attached_to] = true
	for row in st.emblems.duplicate():
		if not (row as Dictionary).has("about"):
			continue
		var card: GameObject = st.objects.get(int(row["about"]))
		if card == null or card.zone != EX:
			st.emblems.erase(row)
			st.zones.get_zone(BF).emblem_ids.erase(int(row["object_id"]))
			engine.layers.forget_grants()


## "For as long as they have a contract counter, when they lose the game, for each artifact and creature they controlled, create a token that's a copy of it."
static func lost(engine: RulesEngine, who: int) -> void:
	var st := engine.state
	var by := st.players[who].contract_by
	if by < 0 or by == who or st.players[by].lost:
		return
	var makes: Array = []
	for o in _bf(engine):
		if (o as GameObject).controller_id == who and (_is_kind(o, "artifact") or _is_kind(o, "creature")):
			var one := AbilityEffect.new()
			one.kind = &"CREATE_TOKEN"
			one.params = {"count": 1, "copy_of": "ID_%d" % (o as GameObject).object_id, "tapped": false}
			makes.append(one)
	if not makes.is_empty():
		engine.put_synthetic(null, by, makes, {})


# --- Illusionary Mask ---------------------------------------------------------------------------------------------------------------------------

static func _masked(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var pid := entry.controller_id
	var pool := ManaPool.new()
	var spent := ""
	for c in entry.ctx.get("act_amounts", {}):
		if str(c) in ["W", "U", "B", "R", "G", "C"]:
			spent += ("{%s}" % str(c)).repeat(int(entry.ctx["act_amounts"][c]))
	pool.add_cost(ManaCost.parse(spent))
	var list := _in(engine, HAND, pid).filter(func(o: GameObject) -> bool: return _is_kind(o, "creature") and _covers(engine, pool, (o.definition as CardDefinition).mana_cost))
	if list.is_empty():
		return
	var one: Variant = _pick(ex, engine, entry, pid, key, "Cast which creature card face down as a 2/2, without paying for it?", list, true, _by_worth(engine, list, true)[0])
	if one is GameObject:
		engine.kw.cast_now(pid, (one as GameObject).object_id, {"mode": "morph", "masked": true}, true)


## Whether this mana could pay that mana cost ({X} is 0). A card without a mana cost can't be paid for (CR 118.6).
static func _covers(engine: RulesEngine, pool: ManaPool, text: String) -> bool:
	if text == "":
		return false
	var cost := ManaCost.parse(text)
	cost.x = 0
	return pool.can_pay(cost) if cost.hybrid.is_empty() else engine.hybrid_variants(cost).any(func(v: Dictionary) -> bool: return int(v.life) == 0 and pool.can_pay(v.cost))


# --- Camouflage ---------------------------------------------------------------------------------------------------------------------------------

## The declare blockers step begins: whether piles are made instead.
static func divide(engine: RulesEngine) -> bool:
	var st := engine.state
	if st.camouflage != st.turn_number or not (st.combat is CombatState) or (st.combat as CombatState).attacker_ids.is_empty() or (st.combat as CombatState).blocks_declared:
		return false
	(st.combat as CombatState).piling = true
	var fx := AbilityEffect.new()
	fx.kind = &"BLIND_PILES"
	engine.put_synthetic(null, engine.blocks_defender(), [fx], {"at_once": true, "back_to": st.active_player_id})
	engine.do_at_once()
	return true


static func _piles(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var cs := st.combat as CombatState
	var foes: Array = cs.attacker_ids.filter(func(a: Variant) -> bool: return st.objects.has(int(a)) and engine.defender_of(int(a)) == pid)
	var mine := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return foes.any(func(a: Variant) -> bool: return engine._can_block(o.object_id, pid, int(a))))
	var piles: Array = []
	var used := {}
	for i in foes.size():
		var open := mine.filter(func(o: GameObject) -> bool: return int(used.get(o.object_id, 0)) <= engine._extra_blocks(o))
		var got: Array = []
		if engine.interactive_seats.has(pid):
			var said: Variant = _pick_many(ex, engine, entry, pid, "%s_%d" % [key, i], "Pile %d of %d: which creatures? Each pile blocks one attacker, chosen at random." % [i + 1, foes.size()], open, open.size())
			if not (said is Array):
				return
			got = said
		else:
			got = _bot_pile(engine, pid, foes, mine, i)
		for o in got:
			used[(o as GameObject).object_id] = int(used.get((o as GameObject).object_id, 0)) + 1
		piles.append(got)
	st.rng.shuffle(foes)
	var blocks := {}
	for i in foes.size():
		var aid := int(foes[i])
		var attacker: GameObject = st.objects[aid]
		var able: Array = (piles[i] as Array).filter(func(o: GameObject) -> bool: return engine._can_block(o.object_id, pid, aid) and engine._block_toll(o.object_id, aid).is_empty())
		if able.size() < engine.min_blockers(attacker):
			able = []
		if able.size() > 1 and engine.single_blocker_only(attacker):
			st.rng.shuffle(able)
			able.resize(1)
		if not (piles[i] as Array).is_empty():
			_tell(engine, pid, "The pile with %s goes to %s." % [", ".join((piles[i] as Array).map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id))), ex._name_of(engine, aid)])
		if not able.is_empty():
			blocks[aid] = able.map(func(o: GameObject) -> int: return o.object_id)
	cs.piling = false
	engine.set_blocks(pid, blocks)


## A bot spreads the creatures that survive any of the attackers over the piles, or all it has when it's in danger.
static func _bot_pile(engine: RulesEngine, pid: int, foes: Array, mine: Array, i: int) -> Array:
	var powers := foes.map(func(a: Variant) -> int: return engine.power_of(engine.state.objects[int(a)]))
	var sum: int = powers.reduce(func(n: int, p: int) -> int: return n + p, 0)
	var top: int = powers.max()
	var in_danger: bool = engine.state.players[pid].life - sum <= 5
	var good := mine.filter(func(o: GameObject) -> bool: return in_danger or engine.toughness_of(o) - o.damage_marked > top)
	return range(good.size()).filter(func(n: int) -> bool: return n % foes.size() == i).map(func(n: int) -> GameObject: return good[n])


# --- Blood of the Martyr ------------------------------------------------------------------------------------------------------------------------

static func _martyrs(engine: RulesEngine) -> Array:
	return engine.state.martyrs.filter(func(row: Dictionary) -> bool: return int(row["turn"]) == engine.state.turn_number and not engine.state.players[int(row["pid"])].lost)


## Before an effect that deals damage: which creatures' damage they take. False while the question is open.
static func martyrs_ready(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, fx: AbilityEffect) -> bool:
	if not str(fx.kind) in HURTS:
		return true
	var st := engine.state
	st.martyred.clear()
	var list := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))
	var at: Variant = fx.params.get("target")
	if str(fx.kind) == "DEAL_DAMAGE":
		if typeof(at) in [TYPE_INT, TYPE_FLOAT]:
			var hit: int = int(entry.targets[int(at)]) if int(at) < entry.targets.size() else NOT_ONE
			list = list.filter(func(o: GameObject) -> bool: return o.object_id == hit)
		elif fx.params.has("who"):
			return true
	for row in _martyrs(engine):
		var pid := int(row["pid"])
		var got: Variant = _saves(engine, pid, list)
		if engine.interactive_seats.has(pid):
			got = _pick_many(ex, engine, entry, pid, "martyr_%d_%d" % [entry.cursor, pid], "Damage dealt to which creature do you take yourself?", list, list.size())
		if not (got is Array):
			return false
		for o in got:
			st.martyred[(o as GameObject).object_id] = pid
	return true


## A bot takes the damage of its own creatures as long as it has plenty of life.
static func _saves(engine: RulesEngine, pid: int, list: Array) -> Array:
	return list.filter(func(o: GameObject) -> bool: return o.controller_id == pid) if engine.state.players[pid].life > 15 else []


## Before combat damage is dealt (CR 510.1): the creatures behind an Illusionary Mask show themselves, and Blood of the Martyr is asked about. False
## while a question is open.
static func before_combat_damage(engine: RulesEngine, cs: CombatState, first_pass: bool, split: bool) -> bool:
	var st := engine.state
	if st.martyrs.is_empty() and not st.objects.values().any(func(o: GameObject) -> bool: return o.zone == BF and o.marks.has("masked")):
		return true
	st.martyred.clear()
	var hurt: Array = []
	for aid in cs.attacker_ids:
		var a: GameObject = st.objects.get(int(aid))
		if a == null or a.zone != BF:
			continue
		var live := engine._live_blockers(cs, int(aid))
		var hits := engine._deals_damage_now(a, first_pass, split) and engine._combat_amount(a) > 0
		var hit_by := live.filter(func(b: GameObject) -> bool: return engine._deals_damage_now(b, first_pass, split) and engine._combat_amount(b) > 0)
		if a.marks.has("masked") and (hits or not hit_by.is_empty()):
			a.unmask()
		for b in live:
			if (b as GameObject).marks.has("masked") and (hits or hit_by.has(b)):
				(b as GameObject).unmask()
		if hits:
			hurt.append_array(live.filter(func(b: GameObject) -> bool: return not hurt.has(b)))
		if not hit_by.is_empty() and not hurt.has(a):
			hurt.append(a)
	for row in _martyrs(engine):
		var pid := int(row["pid"])
		var key := "martyr:%s:%d" % [engine._damage_key(0, first_pass), pid]
		var plan: Dictionary = cs.damage_plans.get_or_add(key, {"took": [], "done": false})
		if not engine.interactive_seats.has(pid):
			plan["took"] = _saves(engine, pid, hurt).map(func(o: GameObject) -> int: return o.object_id)
			plan["done"] = true
		var open := hurt.filter(func(o: GameObject) -> bool: return not (plan["took"] as Array).has(o.object_id))
		if not bool(plan["done"]) and not open.is_empty():
			_ask_martyr(engine, pid, key, open, (plan["took"] as Array).size())
			return false
		for id in plan["took"]:
			st.martyred[int(id)] = pid
	return true


static func _ask_martyr(engine: RulesEngine, pid: int, key: String, open: Array, so_far: int) -> void:
	var st := engine.state
	var dec := PlayerDecision.new()
	dec.decision_id = st.next_stack_id
	dec.kind = &"PICK"
	dec.player_id = pid
	dec.link = "combat_martyr:" + key
	dec.prompt = "Combat damage dealt to which creature do you take yourself? (%d chosen)" % so_far
	dec.optional = true
	dec.min_count = 0
	for o in open:
		dec.candidates.append((o as GameObject).object_id)
		dec.info[str((o as GameObject).object_id)] = {"label": Query.called(o), "detail": "%d/%d" % [engine.power_of(o), engine.toughness_of(o)]}
	st.pending_decision = dec
	st.mode = EngineEnums.EngineMode.AWAITING_DECISION
	st.awaiting = {player_id = pid, type = &"decision", decision_id = dec.decision_id}


# --- Companions ---------------------------------------------------------------------------------------------------------------------------------

## That card waits outside the game as their companion (CR 702.139): in no zone, for everyone to see.
static func reveal_companion(engine: RulesEngine, pid: int, def: CardDefinition, printing: Dictionary) -> GameObject:
	var o := GameObject.new()
	o.object_id = engine.state.next_object_id
	engine.state.next_object_id += 1
	o.owner_id = pid
	o.controller_id = pid
	o.zone = -1
	o.definition = def
	o.printing = printing.duplicate()
	o.instance_uuid = "o%d" % o.object_id
	o.game = weakref(engine.state)
	engine.state.objects[o.object_id] = o
	engine.state.players[pid].companion = o.object_id
	return o


## {3} was paid: it's a card in their hand from here on.
static func take_companion(engine: RulesEngine, pid: int) -> GameObject:
	var st := engine.state
	var o: GameObject = st.objects.get(st.players[pid].companion)
	st.players[pid].companion = 0
	if o == null:
		return null
	st.objects.erase(o.object_id)
	_tell(engine, pid, "%s puts their companion %s into their hand." % [str(st.players[pid].name), Query.called(o)])
	return st.zones.create(pid, HAND, {"definition": o.definition, "printing": o.printing})


# --- Karn Liberated -----------------------------------------------------------------------------------------------------------------------------

## "Restart the game" (CR 727): every card goes back to its owner's deck, commanders to the command zone, except the ones left in exile. The player
## whose ability it was takes the first turn.
static func restart(engine: RulesEngine) -> void:
	var old := engine.state
	var by := int(old.restart["by"])
	var stays: Array = old.restart["cards"]
	old.puppets.clear()
	RulesEngine.Puppets.settle(engine)
	var there := {}
	for z in EngineEnums.ZoneId.values():
		for p in old.players.size():
			var zone: Zone = old.zones.get_zone(int(z), p)
			for id in (zone.object_ids if zone != null else []):
				there[int(id)] = true
	var cards: Array = []
	for o in old.objects.values():
		var it := o as GameObject
		if it == null or not there.has(it.object_id) or it.is_token or it.spell_copy or it.marks.has("melded"):
			continue
		var def: Variant = it.printed_def if it.printed_def != null else (it.front_def if it.front_def != null else it.definition)
		if not (def is CardDefinition) or KeywordRules.Fair.is_attraction(def):
			continue
		cards.append([it.owner_id, def, it.is_commander, it.printing, stays.has(it.object_id)])
		for under in it.merged:
			cards.append([it.owner_id, under, false, {}, false])
	engine.setup(old.rules, int(old.rng_seed) + 7919 * (old.turn_number + 1))
	var st := engine.state
	st.next_object_id = old.next_object_id
	st.next_stack_id = old.next_stack_id
	for p in old.players:
		for kept in ["name", "attraction_names", "sheet_names"]:
			st.players[p.player_id].set(kept, p.get(kept))
	for p in old.players:
		var friend: GameObject = old.objects.get(p.companion)
		if friend != null:
			reveal_companion(engine, p.player_id, friend.definition, friend.printing)
	var ids: Array = []
	for c in cards:
		var goes := EX if bool(c[4]) else (EngineEnums.ZoneId.COMMAND if bool(c[2]) else LIB)
		var made: GameObject = st.zones.create(int(c[0]), goes, {"definition": c[1], "is_commander": bool(c[2]), "printing": c[3]})
		if bool(c[4]) and made != null:
			ids.append(made.object_id)
	for p in st.players:
		engine.shuffle_library(p.player_id)
		p.deck_began = _in(engine, LIB, p.player_id).size() + _in(engine, EngineEnums.ZoneId.COMMAND, p.player_id).size()
	AbilityExecutor.DipperEffects.paint_commanders(engine)
	st.active_player_id = by
	st.priority_player_id = by
	st.awaiting = {player_id = by, type = &"priority"}
	st.restart_put = {"by": by, "ids": ids}
	if engine.restart_fn.is_valid():
		engine.restart_fn.call(by)
		return
	for p in st.players:
		engine.draw_n(p.player_id, 7)
	begin(engine)


## The opening hands are kept: "Then put those cards onto the battlefield under your control." (CR 727.5: before the first turn, so they've been there
## all along when it begins)
static func begin(engine: RulesEngine) -> void:
	var st := engine.state
	if st.restart_put.is_empty():
		return
	var put := st.restart_put
	st.restart_put = {}
	for id in put["ids"]:
		var there: GameObject = st.zones.move(int(id), BF, int(put["by"]))
		if there != null:
			there.summoned_this_turn = false
	engine.process_zone_events()
	engine.sba.check(engine)


# --- Targets ------------------------------------------------------------------------------------------------------------------------------------

## What was put on the stack since the last time ("whenever a spell or ability is put onto the stack", "whenever a player chooses one or more targets").
static func tell_stack(engine: RulesEngine) -> void:
	var st := engine.state
	if st.stack_told == st.next_stack_id or not (st.stack is MagicStack):
		return
	var from := st.stack_told
	st.stack_told = st.next_stack_id
	for e in (st.stack as MagicStack).entries.duplicate():
		var on := e as StackEntry
		if on.stack_id < from or bool(on.ctx.get("at_once", false)):
			continue
		RulesEngine.Events.tell(engine, "EV_STACKED", {"player": on.controller_id, "ctx": {"spell_stack_id": on.stack_id}})
		## (a copy with the targets of what it copies: nobody chose them)
		if (_aims(on) > 0 or waits(on)) and (not bool(on.ctx.get("copy", false)) or bool(on.ctx.get("new_targets", false)) or bool(on.ctx.get("aimed", false))):
			RulesEngine.Events.tell(engine, "EV_AIMED", {"player": on.controller_id, "ctx": {"spell_stack_id": on.stack_id}})


static func _aims(e: StackEntry) -> int:
	return e.targets.filter(func(t: Variant) -> bool: return int(t) != NOT_ONE).size()


## Whether some of its targets are only chosen as it resolves.
static func waits(e: StackEntry) -> bool:
	return bool(e.ctx.get("new_targets", false)) or (e.ctx.has("pick_slots") and not bool(e.ctx.get("picked_targets", false))) or not _modes_open(e).is_empty()


static func _modes_open(e: StackEntry) -> Array:
	return e.effects.filter(func(fx: Variant) -> bool: return fx is AbilityEffect and str((fx as AbilityEffect).kind) == "MODAL" \
		and ((fx as AbilityEffect).params.get("modes", []) as Array).any(func(m: Variant) -> bool: return m is Dictionary and not ((m as Dictionary).get("targets", []) as Array).is_empty()))


## "if it has a single target" (or could still turn out to have one)
static func one_aim(st: GameState, stack_id: int) -> bool:
	for raw in (st.stack as MagicStack).entries if st.stack is MagicStack else []:
		var e := raw as StackEntry
		if e.stack_id != stack_id:
			continue
		var open: Array = e.ctx.get("pick_slots", []) if not bool(e.ctx.get("picked_targets", false)) else []
		var sure := _aims(e) + open.filter(func(s: Dictionary) -> bool: return not bool((s["slot"] as Dictionary).get("optional", false))).size()
		return sure == 1 or (sure == 0 and (not open.is_empty() or not _modes_open(e).is_empty()))
	return false


## "Reselect its target at random. (Select from among all legal targets.)"
static func _reselect(ex: AbilityExecutor, engine: RulesEngine, e: StackEntry) -> void:
	if _aims(e) != 1 or e.targets.size() != e.target_slots.size():
		return
	var at := -1
	for i in e.targets.size():
		at = i if int(e.targets[i]) != NOT_ONE else at
	if not (e.target_slots[at] is Dictionary):
		return
	var before := engine.amount_entry
	engine.amount_entry = e
	var open: Array = AbilityExecutor.StackEffects._options(engine, e, at, [], {}, null)
	engine.amount_entry = before
	if open.is_empty():
		return
	engine.state.rng.shuffle(open)
	var old: Array = e.targets.duplicate()
	e.targets = old.duplicate()
	e.targets[at] = int(open[0])
	_tell(engine, e.controller_id, "Its target, chosen at random: %s." % str(ex._target_option(engine, int(open[0])).get("label", "?")))
	AbilityExecutor.StackEffects._new_aim(engine, e, old, true)


## False while the player who may change the targets is thinking.
static func _battle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, e: StackEntry, source: GameObject, key: String) -> bool:
	if _aims(e) == 0:
		return true
	if not entry.ctx.has(key + "_won"):
		var most := -1
		var won := -1
		for s in _seats(engine, engine.state.active_player_id):
			var top: Array = _in(engine, LIB, s)
			if top.is_empty():
				continue
			var mv := RulesEngine.mana_value(top[0])
			_tell(engine, s, "%s reveals %s (mana value %d)." % [engine.state.players[s].name, ex._name_of(engine, (top[0] as GameObject).object_id), mv])
			if mv >= most:
				won = s if mv > most else -1
				most = mv
		entry.ctx[key + "_won"] = won
	var winner := int(entry.ctx[key + "_won"])
	return winner < 0 or AbilityExecutor.StackEffects.reaim(ex, engine, entry, e, source, {"by_seat": winner, "link": key, "untold": true})


## The targets were chosen just now, as it resolves: what waited for them happens. False while a question is open.
static func late(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, e: StackEntry) -> bool:
	if entry.ctx.has("chaos") and _aims(e) == 1:
		if entry.ctx.has("chaos_did"):
			e.targets = (entry.ctx["chaos_did"] as Array).duplicate()
		else:
			_reselect(ex, engine, e)
			entry.ctx["chaos_did"] = e.targets.duplicate()
	for i in int(entry.ctx.get("battle", 0)):
		if not _battle(ex, engine, entry, e, null, "battle_%d" % i):
			return false
	for used in ["chaos", "chaos_did", "battle"]:
		entry.ctx.erase(used)
	return true


## The same for the modes just chosen: `targets` has a list of targets for each of them. (`own`: the modes with targets of their own)
static func late_modes(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, targets: Array, slots: Array, own: Array) -> bool:
	if not (entry.ctx.has("chaos") or entry.ctx.has("battle")):
		return true
	var all := StackEntry.new()
	for k in ["stack_id", "kind", "object_id", "source_id", "controller_id", "ability_id", "effects", "ctx"]:
		all.set(k, entry.get(k))
	var flat: Array = []
	var its: Array = []
	for i in targets.size():
		if own[i]:
			flat.append_array(targets[i])
			its.append_array(slots[i])
	all.targets = flat
	all.target_slots = its
	if not late(ex, engine, entry, all):
		return false
	var at := 0
	for i in targets.size():
		if own[i]:
			var n := (targets[i] as Array).size()
			targets[i] = all.targets.slice(at, at + n)
			at += n
	return true


# --- Assist (CR 702.132) ------------------------------------------------------------------------------------------------------------------------

## "The first spell you cast during each of your turns has assist." (static `first_assist`), or it says so itself.
static func has_assist(engine: RulesEngine, pid: int, obj: GameObject) -> bool:
	if engine.kw.kw_of(obj).has("assist"):
		return true
	return engine.state.active_player_id == pid and engine.state.players[pid].spells_this_turn.is_empty() \
		and RulesEngine.RuleWords.standing(engine.state, "first_assist").any(func(pair: Array) -> bool: return (pair[0] as GameObject).controller_id == pid)


## The other players who could pay some of it, so that this player can cast it. (`asked`: it may be cast, they're being asked now)
static func helpers(engine: RulesEngine, pid: int, obj: GameObject, asked: bool = false) -> Array:
	if not (obj.definition is CardDefinition) or (obj.definition as CardDefinition).is_land() or not has_assist(engine, pid, obj) or engine._cast_forbidden(obj) \
			or not (asked or engine.kw.timing_ok(pid, obj, "")):
		return []
	return _seats(engine, pid).filter(func(s: int) -> bool: return s != pid and not _xs(engine, pid, s, obj).is_empty())


static func _generic(n: int) -> ManaCost:
	var cost := ManaCost.new()
	cost.generic = n
	return cost


## How much that player has to and may pay so that it can be cast: [least, most]; [] when it can't be done.
static func _share(engine: RulesEngine, pid: int, helper: int, obj: GameObject, extra: Dictionary) -> Array:
	var whole := engine.kw.plan(pid, obj, extra)
	if not bool(whole.ok):
		return []
	var most: int = (whole.cost as ManaCost).generic
	while most > 0 and not engine.can_afford(helper, _generic(most)):
		most -= 1
	if most <= 0:
		return []
	for n in most + 1:
		var part := engine.kw.plan(pid, obj, extra.merged({"assist": n, "helper": helper}, true))
		if bool(part.ok) and engine.kw.afford(pid, obj, part.cost, part.get("tap_ids", [])):
			return [n, most]
	return []


## What X can be with their help ([-1] for a spell without {X}).
static func _xs(engine: RulesEngine, pid: int, helper: int, obj: GameObject) -> Array:
	if not engine.kw.asks_x(obj.definition):
		return [-1] if not _share(engine, pid, helper, obj, {}).is_empty() else []
	return range(1, 31).filter(func(x: int) -> bool: return not _share(engine, pid, helper, obj, {"x": x}).is_empty())


static func _assist(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var obj: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
	if obj == null or not obj.zone in [HAND, EngineEnums.ZoneId.COMMAND]:
		return
	if not entry.ctx.has(key):
		var can := helpers(engine, pid, obj, true)
		if can.is_empty():
			return
		entry.ctx[key] = int(can[0])
		if can.size() > 1:
			var whom := ex._ask(engine, entry, pid, key + "_who", "Who do you ask for help?", can.map(func(s: int) -> Dictionary: return {"value": s, "label": st.players[s].name, "detail": ""}))
			if whom.s == "paused":
				entry.ctx.erase(key)
				return
			if whom.s == "picked":
				entry.ctx[key] = int(whom.value)
	var helper := int(entry.ctx[key])
	var called := ex._name_of(engine, obj.object_id)
	var extra := {}
	if not entry.ctx.has(key + "_n"):
		var xs := _xs(engine, pid, helper, obj)
		if xs.is_empty():
			return
		if int(xs[0]) >= 0:
			xs.reverse()
			var big := ex._ask(engine, entry, pid, key + "_x", "%s: what is X, with their help?" % called, xs.map(func(x: int) -> Dictionary: return {"value": x, "label": "X = %d" % x, "detail": ""}))
			if big.s == "paused":
				return
			extra["x"] = int(big.value) if big.s == "picked" else int(xs[0])
		var span := _share(engine, pid, helper, obj, extra)
		if span.is_empty():
			return
		## (a bot helps only when it gets something out of it: Yume's card)
		var auto := int(span[1]) if int(span[1]) > 0 and int(span[0]) <= 1 and RulesEngine.RuleWords.standing(st, "first_assist").any(func(pair: Array) -> bool:
			return (pair[0] as GameObject).controller_id == pid) else 0
		var pays := ex._ask(engine, entry, helper, key + "_pays", "%s casts %s and asks for your help: how much of its cost do you pay? (They need at least {%d}.)" % [st.players[pid].name, called, int(span[0])],
			range(int(span[1]) + 1).map(func(n: int) -> Dictionary: return {"value": n, "label": "Nothing" if n == 0 else "Pay {%d}" % n, "detail": ""}))
		if pays.s == "paused":
			return
		entry.ctx[key + "_n"] = int(pays.value) if pays.s == "picked" else mini(auto, 1)
		entry.ctx[key + "_extra"] = extra
		_tell(engine, helper, "%s %s." % [st.players[helper].name, "doesn't help pay for %s" % called if int(entry.ctx[key + "_n"]) == 0 else "pays {%d} of %s's cost" % [int(entry.ctx[key + "_n"]), called]])
	var n := int(entry.ctx[key + "_n"])
	var how: Dictionary = (entry.ctx[key + "_extra"] as Dictionary).duplicate()
	if n > 0:
		how.merge({"assist": n, "helper": helper})
	var plain := engine.kw.plan(pid, obj, how)
	if not bool(plain.ok) or not engine.kw.afford(pid, obj, plain.cost, plain.get("tap_ids", [])):
		_tell(engine, pid, "%s can't be cast without more help." % called)
		return
	if AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, pid, obj.object_id, how, false) == "cast" and n > 0:
		engine.pay_now(helper, _generic(n))
