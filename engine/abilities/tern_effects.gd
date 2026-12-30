extends "res://engine/abilities/doing.gd"
## What TernWords reads (engine/cards/tern_words.gd). Asked by SwiftEffects after its own.
##
## Effects:
##   VERMIN          {spec}: players in turn pay life until nobody does; each makes that many such tokens
##   WEIRDED         a draw is revealed first; anybody else may pay 2 life to put it into the graveyard instead
##   UNBLOCK         ~ leaves combat and can't block this turn; what only it blocked is unblocked
##   SANDS           {who}: that player's tapped artifacts, creatures and lands untap while their untapped ones become tapped
##   GAMBIT          everybody reveals a card from their hand; creature cards with the lowest mana value go onto the battlefield
##   VOW             {name}: each player keeps one creature, with such a counter, and sacrifices the rest; a creature can't attack you while it has it
##   TAKE_AIMED      the creature the trigger's spell is aimed at is yours this turn, untapped and with haste when it's your turn
##   ESTARK          {target}: can't be blocked if it attacks; it and what it blocks deal no combat damage if it blocks
##   STARRIX         {n}: the top cards are exiled until n of them are permanent cards, those go onto the battlefield
##   SWAP_KIND       {target}: that permanent and the one the trigger is about change controllers
##   SPREAD_OUT      a nonlegendary token copy of ~ attacks each opponent ~ doesn't, until end of combat
##   TWIN_BOND       ~ is sacrificed when the token just made leaves the battlefield
##   BRAWL           {target}: it deals its power to each other creature of its controller, then they do the same to it
##   BASALT          {spec}: at end of combat what blocked ~ is sacrificed by its controller, who gets that token for it (BASALT_END)
##   CALM            attacking doesn't tap your creatures this combat while ~ is untapped (RulesEngine._calm)
##   OPEN_HAND       {who}: that player's hand is shown while ~ stays on the battlefield (FixedWords.shown_hand)
##   ANSWER_ALL      counters all spells and abilities your opponents control; NOTED answered is how many
##   FORGED          the trigger's spell is exiled with ~ as it resolves
##   SPRY            two creatures you choose get +X/+X and trample and you draw X, X being the difference of their powers
##   BURY_COST       ~ and the creature cards that were sacrificed for the cost are exiled
##   DREW            {who}: remembers how many cards they have drawn; DREW_SINCE is how many more it has been since
##   TOLL_HAND       the player whose turn it is can't attack you this combat unless they pay {1} for each card in their hand
##   SPOILS          the cards just exiled in two piles: the one an opponent chooses to your hand, the other to your graveyard
##   LIFE_AGAIN           you may pay as much life as the trigger's ability cost, to copy that ability
##   SUNBURST        everybody spares a creature, the others none stronger than yours; the rest is exiled
##   LESSER          {target, keywords}: another attacking creature with less power than that one gets those keywords this turn
##   TOP_FREE        you may play the top card of your library without paying its mana cost
##   EITHER          {name}: such a counter on one of the permanents that were just moved
##   SHUT_PORTAL     ~ is sacrificed and one of the cards exiled with it, at random, goes to its owner's hand
##   CLASH_OFF       {target, n}: its owner puts it on top of their library and takes n damage, or puts it on the bottom
##   DENIZEN         an opponent may gain control of a creature of yours they choose while ~ is on the battlefield
##   ONE_BACK        {counter}: one of the creatures that just died returns tapped under its owner's control with such a counter
##   CLAW            the card just exiled may be cast by discarding a card
##   WAKE_PAID       {query, cost}: the trigger's player untaps any number of such creatures of theirs for that much each
##   SYLVAN          {n, life}: n cards you drew this turn each cost that much life or go back on top of your library
##   LORE            {target, cost}: that player chooses a card in your graveyard, another one each time you pay; the last one goes to your hand
##   TARIFF          each player sacrifices their creature with the greatest mana value or pays its mana cost
##   SCROLL_RACK     cards from your hand trade places with as many from the top of your library
##   OGRE            each player secretly chooses a number; the highest lose that much life, and ~ gets two +1/+1 counters when that's you
##   JESTER          {target}: that player's new hand is as many cards as it has, which you choose from it and their library
##   ULALEK          copies all your spells on the stack, then all your other abilities on it
##   X_BECOMES       {n}: the X of the trigger's spell or ability
##   GARTH           {names}: you choose one of them that ~ hasn't given yet; a copy of that card is there to be cast
##   GLUNTCH         a player gets two +1/+1 counters on a creature, a second one draws a card, a third one makes two Treasures
##   CLARION         for each of five permanents you choose, a card with the same name may come from your library, tapped
##   CLANS           one of three creature cards with different names from your library goes to your hand, at random
##   EITHER_SHOWN    you reveal a card from your hand or the top card of your library; a creature card goes onto the battlefield
##   SPELL_AWAY      the trigger's spell is exiled from the stack, with ~
##   RAID_ANEW       ~ attacks a random opponent it didn't attack in your last combat if able; it's tapped when there is none
##
## Amounts: AIMS_THINGS (permanents and players the trigger's spell is aimed at), DREW_SINCE {who}, MOVED_X (1 when the mana cost of what was
## moved last has {X} in it), AIMED_MV (the mana values of all targets together).
## No class_name: preload it (SwiftEffects.TernEffects).

const PloverEffects := preload("res://engine/abilities/plover_effects.gd")
const KINDS := ["VERMIN", "WEIRDED", "UNBLOCK", "SANDS", "GAMBIT", "VOW", "TAKE_AIMED", "ESTARK", "STARRIX", "SWAP_KIND", "SPREAD_OUT", "TWIN_BOND", "BRAWL", "BASALT",
	"BASALT_END", "CALM", "OPEN_HAND", "ANSWER_ALL", "FORGED", "SPRY", "BURY_COST", "DREW", "TOLL_HAND", "SPOILS", "LIFE_AGAIN", "SUNBURST", "LESSER", "TOP_FREE", "EITHER",
	"SHUT_PORTAL", "CLASH_OFF", "DENIZEN", "ONE_BACK", "CLAW", "WAKE_PAID", "SYLVAN", "LORE", "TARIFF", "SCROLL_RACK", "OGRE", "JESTER", "ULALEK", "X_BECOMES", "GARTH",
	"GLUNTCH", "CLARION", "CLANS", "EITHER_SHOWN", "RAID_ANEW", "SPELL_AWAY"]


static func handles(kind: String) -> bool:
	return kind in KINDS or PloverEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if PloverEffects.handles(str(fx.kind)):
		PloverEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"VERMIN":
			_vermin(ex, engine, entry, source, p)
		"WEIRDED":
			_weirded(ex, engine, entry, source)
		"UNBLOCK":
			var cs := st.combat as CombatState
			var me := ex._own(engine, entry)
			if me == null or me.zone != BF or cs == null:
				return
			for a in cs.blockers.keys():
				var by: Array = cs.blockers[a]
				if by.has(me.object_id):
					by.erase(me.object_id)
					## (another blocker that has left since still counts: 0 stands for it, CR 509.1h)
					if by.is_empty():
						cs.blockers.erase(a)
			_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Can't block"], "duration": "END_OF_TURN"})
		"SANDS":
			for who in ex._players_for(engine, entry, str(p["who"])):
				var there := _of(engine, int(who)).filter(func(o: GameObject) -> bool: return _like(o, o, {"type_any": ["artifact", "creature", "land"]}))
				var tapped := there.filter(func(o: GameObject) -> bool: return o.tapped)
				var fresh := there.filter(func(o: GameObject) -> bool: return not o.tapped)
				_do(ex, engine, entry, source, "UNTAP_EACH", {"query": {"ids": _ids(tapped)}})
				_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": _ids(fresh)}})
		"GAMBIT":
			var shown: Array = []
			for seat in _seats(engine, st.active_player_id):
				var hand := _in(engine, HAND, int(seat))
				## (a bot shows the best creature card it has: the lowest one wins, but only one that's worth it helps)
				var beasts := hand.filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"}))
				beasts.sort_custom(func(a: GameObject, b: GameObject) -> bool: return RulesEngine.mana_value(a) < RulesEngine.mana_value(b))
				var one: Variant = _pick(ex, engine, entry, int(seat), "gambit_%d" % int(seat), "Choose a card in your hand. Everybody reveals theirs; creature cards with the lowest mana value go onto the battlefield",
					hand, false, beasts[0] if not beasts.is_empty() else null)
				if one is String:
					return
				if one != null:
					shown.append(one)
			for o in shown:
				_tell(engine, (o as GameObject).owner_id, "%s reveals %s." % [st.players[(o as GameObject).owner_id].name, ex._name_of(engine, (o as GameObject).object_id)])
			var low := shown.filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"}))
			if low.is_empty():
				return
			var least: int = low.map(func(o: GameObject) -> int: return RulesEngine.mana_value(o)).min()
			for o in low.filter(func(c: GameObject) -> bool: return RulesEngine.mana_value(c) == least):
				st.zones.move((o as GameObject).object_id, BF, (o as GameObject).owner_id)
		"VOW":
			var kept: Array = []
			for seat in _seats(engine, st.active_player_id):
				var mine := _creatures(engine, int(seat))
				var one: Variant = _pick(ex, engine, entry, int(seat), "vow_%d" % int(seat), "Put a %s counter on which creature you control? You sacrifice the others" % str(p["name"]), mine, false, _best(engine, mine))
				if one is String:
					return
				if one != null:
					kept.append(one)
			for o in kept:
				engine.add_counters(o, str(p["name"]), 1, pid)
			var gone := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and not kept.has(o) and engine.can_be_sacrificed(o))
			for o in gone:
				st.zones.sacrifice((o as GameObject).object_id)
			_do(ex, engine, entry, source, "PUMP", {"each": {"ids": _ids(kept)}, "power": 0, "toughness": 0, "keywords": ["Can't attack you or your planeswalkers"],
				"duration": {"while": "COUNTER", "name": str(p["name"])}})
		"TAKE_AIMED":
			var spell_of: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			for t in (spell_of.targets if spell_of != null else []):
				var prey: GameObject = st.objects.get(int(t))
				if prey == null or prey.zone != BF:
					continue
				AbilityExecutor.Holding.give(engine, entry, prey, pid, "END_OF_TURN")
				if st.active_player_id == pid:
					engine.untap(prey)
					_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [prey.object_id]}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"})
				break
		"ESTARK":
			var sly := _target(engine, entry, p)
			var fight := st.combat as CombatState
			if sly == null or sly.zone != BF or fight == null:
				return
			if fight.attacker_ids.has(sly.object_id):
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [sly.object_id]}, "power": 0, "toughness": 0, "keywords": ["Unblockable"], "duration": "END_OF_TURN"})
			var met: Array = fight.blockers.keys().filter(func(a: Variant) -> bool: return (fight.blockers[a] as Array).has(sly.object_id))
			if not met.is_empty():
				for id in met + [sly.object_id]:
					_do(ex, engine, entry, source, "SHIELD", {"combat": true, "from": {"oid": int(id)}, "to": {"object": {}, "player": "ANY"}, "until": "COMBAT"})
		"STARRIX":
			var want := ex._value(engine, entry, source, p["n"])
			var good: Array = []
			for o in _in(engine, LIB, pid):
				if good.size() >= want:
					break
				var out: GameObject = st.zones.move((o as GameObject).object_id, EX, pid)
				if out != null and _like(out, out, {"permanent": true}):
					good.append(out)
			for o in good:
				if (o as GameObject).zone == EX:
					st.zones.move((o as GameObject).object_id, BF, pid)
		"SWAP_KIND":
			var theirs := _target(engine, entry, p)
			var mine: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			if theirs == null or mine == null or theirs.zone != BF or mine.zone != BF or theirs.controller_id == mine.controller_id:
				return
			var had := [mine.controller_id, theirs.controller_id]
			AbilityExecutor.Holding.give(engine, entry, mine, int(had[1]))
			AbilityExecutor.Holding.give(engine, entry, theirs, int(had[0]))
		"SPREAD_OUT":
			var cs := st.combat as CombatState
			if cs == null or source == null:
				return
			var hit := int(cs.defenders.get(entry.source_id, -1))
			for seat in _seats(engine, pid):
				if int(seat) == pid or int(seat) == hit or (entry.ctx.get_or_add("spread", []) as Array).has(int(seat)):
					continue
				entry.ctx["created_ids"] = []
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "SELF", "count": 1, "except": {"nonlegendary": true}, "tapped": true, "attacking": true})
				if engine.asking():
					return
				(entry.ctx["spread"] as Array).append(int(seat))
				for id in (entry.ctx.get("created_ids", []) as Array).duplicate():
					if cs.attacker_ids.has(int(id)):
						cs.attacked.erase(int(id))
						cs.defenders[int(id)] = int(seat)
					AbilityExecutor.SwiftEffects._at_step(engine, entry, "END_COMBAT", "ANY", int(id), "SACRIFICE")
		"TWIN_BOND":
			for id in entry.ctx.get("created_ids", []):
				AbilityExecutor.SwiftEffects._once(engine, entry, "GONE", int(id), entry.source_id, "SACRIFICE")
		"BRAWL":
			var bull := _target(engine, entry, p)
			if bull == null or bull.zone != BF:
				return
			var herd := _creatures(engine, bull.controller_id).filter(func(o: GameObject) -> bool: return o != bull)
			var might := engine.power_of(bull)
			for o in herd:
				engine.damage_object(bull, o, might)
			for o in herd:
				engine.damage_object(o, bull, engine.power_of(o))
		"BASALT":
			_do(ex, engine, entry, source, "LATER", {"step": "END_COMBAT", "ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "targets": [], "restrictions": [],
				"effects": [{"kind": "BASALT_END", "params": {"id": int(entry.ctx.get("object_id", 0)), "spec": p["spec"]}}]}})
		"BASALT_END":
			var stuck: GameObject = st.objects.get(int(p["id"]))
			if stuck == null or stuck.zone != BF or not engine.can_be_sacrificed(stuck):
				return
			var whose := stuck.controller_id
			st.zones.sacrifice(stuck.object_id)
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"spec": p["spec"], "count": 1, "tapped": false, "for": "PID_%d" % whose})
		"CALM":
			var calm := ex._own(engine, entry)
			if calm != null:
				calm.marks["calm"] = [pid, st.turn_number, st.combats_this_turn]
		"OPEN_HAND":
			var spy := ex._own(engine, entry)
			if spy != null and spy.zone == BF:
				for who in ex._players_for(engine, entry, str(p["who"])):
					(spy.marks.get_or_add("open_hands", []) as Array).append(int(who))
					_tell(engine, int(who), "%s's hand is shown while %s is on the battlefield." % [st.players[int(who)].name, ex._name_of(engine, spy.object_id)])
		"ANSWER_ALL":
			var gone := 0
			for e in (st.stack as MagicStack).entries.duplicate():
				if (e as StackEntry).stack_id != entry.stack_id and (e as StackEntry).controller_id != pid and engine.counter_entry((e as StackEntry).stack_id):
					gone += 1
			entry.ctx["noted_answered"] = gone
		"FORGED":
			var hot: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			if hot != null and hot.kind == StackEntry.Kind.SPELL:
				hot.ctx["exile_self"] = true
				hot.ctx["exiled_by"] = entry.source_id
		"SPRY":
			var pack := _creatures(engine, pid)
			pack.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
			if pack.size() > 2:
				pack.insert(1, pack.pop_back())  ## (the bot takes the first two: its strongest and its weakest)
			var two: Variant = _pick_many(ex, engine, entry, pid, "spry", "Choose exactly two creatures you control", pack, 2, true)
			if two == null or (two as Array).size() < 2:
				return
			var gap := absi(engine.power_of(two[0]) - engine.power_of(two[1]))
			_do(ex, engine, entry, source, "PUMP", {"each": {"ids": _ids(two)}, "power": gap, "toughness": gap, "keywords": ["Trample"], "duration": "END_OF_TURN"})
			if gap > 0:
				_do(ex, engine, entry, source, "DRAW", {"n": gap})
		"BURY_COST":
			var spent: Array = (entry.ctx.get("tally_cost", []) as Array).filter(func(o: Variant) -> bool: return o is GameObject).map(func(o: GameObject) -> int: return o.object_id)
			for seat in _seats(engine, pid):
				for o in _in(engine, GY, int(seat)):
					var from := (o as GameObject).linked_from
					if from == entry.source_id or (o as GameObject).object_id == entry.source_id or (spent.has(from) and _like(o, o, {"type": "creature"})):
						st.zones.move((o as GameObject).object_id, EX, int(seat))
		"DREW":
			for who in ex._players_for(engine, entry, str(p["who"])):
				entry.ctx["drew_from"] = st.players[int(who)].draws_this_turn
		"TOLL_HAND":
			var foe := int(entry.ctx.get("player_id", st.active_player_id))
			var bill := ManaCost.parse("{%d}" % _in(engine, HAND, foe).size())
			var paid := KeywordEffects._pay_question(ex, engine, entry, foe, "toll_hand", "Pay %s to be able to attack %s this combat?" % [bill.to_text(), st.players[pid].name], engine.can_afford(foe, bill))
			if paid == "paused":
				return
			if paid != "yes" or not engine.pay_now(foe, bill):
				st.orders.append({"who": foe, "turns": st.players[foe].turns_taken - 1, "combat": st.combats_this_turn, "rule": {"no_attack_seat": pid}})
				_tell(engine, foe, "%s can't attack %s this combat." % [st.players[foe].name, st.players[pid].name])
		"SPOILS":
			_spoils(ex, engine, entry)
		"LIFE_AGAIN":
			var first: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			var life := int(first.ctx.get("life_paid", 0)) if first != null else 0
			if not entry.ctx.has("again"):
				if life <= 0:
					return
				var yes := KeywordEffects._pay_question(ex, engine, entry, pid, "again_q", "Pay %d life again to copy that ability?" % life, st.players[pid].can_pay(life))
				if yes == "paused":
					return
				entry.ctx["again"] = yes == "yes"
				if yes == "yes":
					engine.pay_life(pid, life)
			if bool(entry.ctx["again"]):
				_do(ex, engine, entry, source, "COPY_ENTRY", {"of": "TRIGGER"})
		"SUNBURST":
			var own := _creatures(engine, pid)
			var star: Variant = _pick(ex, engine, entry, pid, "sunburst", "Choose a creature you control. Each opponent then spares one with no more power than it; the others are exiled", own, false, _best(engine, own))
			if star == null or star is String:
				return
			var safe: Array = [star]
			for seat in _seats(engine, pid):
				if int(seat) == pid:
					continue
				var small := _creatures(engine, int(seat)).filter(func(o: GameObject) -> bool: return engine.power_of(o) <= engine.power_of(star))
				var kept: Variant = _pick(ex, engine, entry, int(seat), "sunburst_%d" % int(seat), "Choose a creature you control to keep. The others are exiled", small, false, _best(engine, small))
				if kept is String:
					return
				if kept != null:
					safe.append(kept)
			var lost := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and not safe.has(o))
			_do(ex, engine, entry, source, "MOVE_ALL", {"query": {"ids": _ids(lost)}, "to": "EXILE"})
		"LESSER":
			var lead := _target(engine, entry, p)
			var pack2 := st.combat as CombatState
			if lead == null or lead.zone != BF or pack2 == null:
				return
			var weaker := _bf(engine).filter(func(o: GameObject) -> bool: return o != lead and pack2.attacker_ids.has(o.object_id) and engine.power_of(o) < engine.power_of(lead))
			var one: Variant = _pick(ex, engine, entry, pid, "lesser", "Choose another attacking creature with less power than %s" % ex._name_of(engine, lead.object_id), weaker, false, _best(engine, weaker))
			if one != null and not one is String:
				_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [(one as GameObject).object_id]}, "power": 0, "toughness": 0, "keywords": p["keywords"], "duration": "END_OF_TURN"})
		"TOP_FREE":
			if not entry.ctx.has("top_free"):
				entry.ctx["top_free"] = true
				entry.ctx["shown"] = _ids(_in(engine, LIB, pid).slice(0, 1))
				entry.ctx["shown_zone"] = LIB
			_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "SHOWN", "lands": true})
		"EITHER":
			var there: Array = (entry.ctx.get("moved_ids", []) as Array).map(func(id: Variant) -> GameObject: return st.objects.get(int(id))) \
				.filter(func(o: GameObject) -> bool: return o != null and o.zone == BF)
			var marked: Variant = _pick(ex, engine, entry, pid, "either_%s" % str(p["name"]), "Put a %s counter on which one?" % str(p["name"]), there, false, _best(engine, there))
			if marked != null and not marked is String:
				engine.add_counters(marked, str(p["name"]), 1, pid)
		"SHUT_PORTAL":
			var held: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH")
			var portal := ex._own(engine, entry)
			if portal != null and portal.zone == BF and engine.can_be_sacrificed(portal):
				st.zones.sacrifice(portal.object_id)
			if not held.is_empty():
				var lucky: GameObject = held[st.rng.randi_range(0, held.size() - 1)]
				st.zones.move(lucky.object_id, HAND, lucky.owner_id)
		"CLASH_OFF":
			var shoved := _target(engine, entry, p)
			if shoved == null or shoved.zone != BF:
				return
			var keeper := shoved.owner_id
			var ans := ex._ask(engine, entry, keeper, "clash_off", "%s goes into your library. Where?" % ex._name_of(engine, shoved.object_id), [
				{"value": "TOP", "label": "On top, and take %d damage" % int(p["n"]), "detail": ""}, {"value": "BOTTOM", "label": "On the bottom", "detail": ""}])
			if ans.s == "paused":
				return
			var on_top := str(ans.value) == "TOP" if ans.s == "picked" else (st.players[keeper].life > 10 and RulesEngine.mana_value(shoved) >= 3)
			if on_top:
				st.zones.move(shoved.object_id, LIB, keeper)
				ex._damage_player(engine, entry, keeper, int(p["n"]))
			else:
				engine.put_library_bottom(shoved.object_id, keeper)
		"DENIZEN":
			var rival := engine.next_opponent(pid)
			var stock := _creatures(engine, pid)
			var taken: Variant = _pick(ex, engine, entry, rival, "denizen", "Gain control of which of %s's creatures while %s is on the battlefield?" % [st.players[pid].name, ex._name_of(engine, entry.source_id)],
				stock, true, _best(engine, stock))
			if taken != null and not taken is String:
				AbilityExecutor.Holding.give(engine, entry, taken, rival, {"while": "SOURCE"})
		"ONE_BACK":
			var fallen: Array = entry.ctx.get("object_ids", [])
			var cards: Array = []
			for seat in _seats(engine, pid):
				cards.append_array(_in(engine, GY, int(seat)).filter(func(o: GameObject) -> bool: return fallen.has(o.linked_from)))
			var chosen: Variant = _pick(ex, engine, entry, pid, "one_back", "Return which one to the battlefield?", cards, false, _best(engine, cards))
			if chosen == null or chosen is String:
				return
			((chosen as GameObject).marks.get_or_add("enter_with", []) as Array).append({"name": str(p["counter"]), "n": 1})
			var back: GameObject = st.zones.move((chosen as GameObject).object_id, BF, (chosen as GameObject).owner_id)
			if back != null:
				engine.land_tapped(back)
		"CLAW":
			var found: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "IT").filter(func(o: GameObject) -> bool: return AbilityExecutor.PlayEffects._can_now(engine, pid, o, false))
			if found.is_empty():
				return
			var prize: GameObject = found[found.size() - 1]
			var hand := _in(engine, HAND, pid)
			hand.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
			var given: Variant = _pick(ex, engine, entry, pid, "claw", "Discard which card to cast %s?" % ex._name_of(engine, prize.object_id), hand, true)
			if given == null or given is String:
				return
			if AbilityExecutor.PlayEffects._cast_one(ex, engine, entry, pid, prize.object_id, {}) == "cast":
				engine.discard_card(pid, (given as GameObject).object_id)
		_:
			_more(ex, engine, entry, source, fx)


## "Separate them into two piles. An opponent chooses one of those piles. Put that pile into your hand and the other into your graveyard."
static func _spoils(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var there: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "ALL")
	if there.is_empty():
		return
	var one: Variant = null
	if engine.interactive_seats.has(pid):
		one = _pick_many(ex, engine, entry, pid, "spoils", "Make two piles: pick a card for the first pile, or stop and the rest makes the second", there, there.size())
		if one == null:
			return
	else:
		## (the bot makes them worth about the same)
		one = []
		var sum := 0
		var sorted := there.duplicate()
		sorted.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
		for o in sorted:
			if sum <= 0:
				(one as Array).append(o)
			sum += (_worth(engine, o) + 1) * (1 if sum <= 0 else -1)
	var two := there.filter(func(o: GameObject) -> bool: return not (one as Array).has(o))
	var names := func(pile: Array) -> String: return ", ".join(PackedStringArray(pile.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id)))) if not pile.is_empty() else "no cards"
	var worth := func(pile: Array) -> int: return pile.reduce(func(n: int, o: GameObject) -> int: return n + _worth(engine, o) + 1, 0)
	var rival := engine.next_opponent(pid)
	var ans := ex._ask(engine, entry, rival, "spoils_take", "Which pile goes to %s's hand? The other goes to their graveyard." % st.players[pid].name, [
		{"value": 1, "label": "Pile 1: %s" % str(names.call(one)), "detail": ""}, {"value": 2, "label": "Pile 2: %s" % str(names.call(two)), "detail": ""}])
	if ans.s == "paused":
		return
	var first := int(ans.value) == 1 if ans.s == "picked" else int(worth.call(one)) <= int(worth.call(two))
	for o in (one if first else two):
		st.zones.move((o as GameObject).object_id, HAND, (o as GameObject).owner_id)
	for o in (two if first else one):
		st.zones.move((o as GameObject).object_id, GY, (o as GameObject).owner_id)


## "Starting with you, each player may pay any amount of life. Repeat this process until no one pays life. Each player creates a 1/1 black Rat
## creature token for each 1 life they paid this way."
static func _vermin(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var st := engine.state
	var seats := _seats(engine, entry.controller_id)
	var paid := {}
	for round in 100:
		var any := false
		for seat in seats:
			var me: PlayerState = st.players[int(seat)]
			var most := maxi(0, me.life - int(paid.get(seat, 0))) if me.can_pay(1) else 0
			if most <= 0:
				continue
			var options: Array = range(0, most + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""})
			var ans := ex._ask(engine, entry, int(seat), "vermin_%d_%d" % [round, int(seat)], "Pay how much life? You get a token for each (%d so far)" % int(paid.get(seat, 0)), options, false)
			if ans.s == "paused":
				return
			## (a bot stays at 15 life or more, and pays once)
			var n := int(ans.value) if ans.s == "picked" else (clampi((most - 15) / 2, 0, 8) if round == 0 else 0)
			if n > 0:
				any = true
				paid[seat] = int(paid.get(seat, 0)) + n
		if not any:
			break
	for seat in paid:
		engine.pay_life(int(seat), int(paid[seat]))
	for seat in seats:
		if int(paid.get(seat, 0)) > 0:
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"spec": p["spec"], "count": int(paid[seat]), "tapped": false, "for": "PID_%d" % int(seat)})


## "If a player would draw a card, they reveal it instead. Then any other player may pay 2 life. If a player does, put that card into its owner's
## graveyard. Otherwise, that player draws a card."
static func _weirded(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var who := int(entry.ctx.get("player_id", entry.controller_id))
	var top := _in(engine, LIB, who)
	if not top.is_empty():
		var card: GameObject = top[0]
		var name := ex._name_of(engine, card.object_id)
		if not entry.ctx.has("weird_told"):
			entry.ctx["weird_told"] = true
			_tell(engine, who, "%s reveals %s instead of drawing it." % [st.players[who].name, name])
		for seat in _seats(engine, who):
			if int(seat) == who:
				continue
			var me: PlayerState = st.players[int(seat)]
			var pays := false
			if me.can_pay(2):
				var ans := ex._ask_yes_no(engine, entry, int(seat), "weird_%d" % int(seat), "%s would draw %s. Pay 2 life to put it into their graveyard?" % [st.players[who].name, name], [card.object_id])
				if ans.s == "paused":
					return
				pays = bool(ans.value) if ans.s == "picked" else (me.life > 15 and not _like(card, card, {"type": "land"}) and _worth(engine, card) >= 4)
			if pays:
				engine.pay_life(int(seat), 2)
				_tell(engine, int(seat), "%s pays 2 life: %s goes to the graveyard." % [me.name, name])
				st.zones.move(card.object_id, GY, card.owner_id)
				return
	_do(ex, engine, entry, source, "DRAW", {"n": 1, "who": "PID_%d" % who})


## What only an event can answer (a trigger's `only_when`), true for everything else.
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## "if it wasn't put onto the battlefield with this ability"
	if how.has("not_by_me"):
		var came: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		return came == null or source == null or int(came.marks.get("put_by", 0)) != source.object_id
	## "if one or more permanents were sacrificed to activate it"
	if how.has("fed"):
		var used: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(ctx.get("spell_stack_id", 0)))
		return used != null and bool(used.ctx.get("fed", false))
	## "if life was paid to activate it"
	if how.has("life_paid"):
		var acted: StackEntry = engine.state.stack.entries.filter(func(e: Variant) -> bool: return (e as StackEntry).stack_id == int(ctx.get("spell_stack_id", 0))).reduce(
			func(_a: Variant, e: Variant) -> Variant: return e, null)
		return acted != null and int(acted.ctx.get("life_paid", 0)) > 0
	return PloverEffects.lets(engine, source, how, ctx)


## Player words TernWords writes, null for others.
static func players(_engine: RulesEngine, _entry: StackEntry, _who: String) -> Variant:
	return null


## Amounts TernWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var plover: Variant = PloverEffects.value(ex, engine, entry, source, d)
	if plover != null:
		return plover
	var st := engine.state
	match str(d.get("expr", "")):
		"AIMS_THINGS":
			var e: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			return (e.targets if e != null else []).filter(func(t: Variant) -> bool:
				var o: GameObject = st.objects.get(int(t))
				return TargetingManager.decode_player(int(t)) >= 0 or (o != null and o.zone == BF)).size()
		"DREW_SINCE":
			var who: Array = ex._players_for(engine, entry, str(d["who"]))
			return maxi(0, st.players[int(who[0])].draws_this_turn - int(entry.ctx.get("drew_from", 0))) if not who.is_empty() else 0
		"MOVED_X":
			var o2: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			return 1 if o2 != null and o2.definition is CardDefinition and (o2.definition as CardDefinition).mana_cost.contains("{X}") else 0
		"AIMED_MV":
			return entry.targets.reduce(func(sum: int, t: Variant) -> int:
				var o3: GameObject = st.objects.get(int(t))
				return sum + (RulesEngine.mana_value(o3) if o3 != null else 0), 0)
	return null


# --- The cards that ask for something nobody else does ----------------------------------------------------------------------------------

## The rest of KINDS (`apply` is long enough).
static func _more(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var person := engine.interactive_seats.has(pid)
	match str(fx.kind):
		"WAKE_PAID":
			_wake_paid(ex, engine, entry, source, p)
		"SYLVAN":
			_sylvan(ex, engine, entry, int(p["n"]), int(p["life"]))
		"LORE":
			_lore(ex, engine, entry, p)
		"TARIFF":
			_tariff(ex, engine, entry)
		"SCROLL_RACK":
			_scroll_rack(ex, engine, entry, source)
		"OGRE":
			var nums := {}
			var most: int = st.players.map(func(pl: PlayerState) -> int: return pl.life).max()
			var choices := range(0, maxi(most, 20) + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""})
			for seat in _seats(engine, st.active_player_id):
				var ans := ex._ask(engine, entry, int(seat), "ogre_%d" % int(seat), "Secretly choose a number. Whoever has the highest loses that much life%s" % (", and you get two +1/+1 counters for it" if int(seat) == pid else ""), choices)
				if ans.s == "paused":
					return
				## (a bot stays low, and goes a little higher when the counters are its own)
				nums[seat] = int(ans.value) if ans.s == "picked" else ((entry.stack_id * 7 + int(seat)) % 3 + (2 if int(seat) == pid else 0))
			var top: int = nums.values().max()
			for seat in nums:
				_tell(engine, int(seat), "%s chose %d." % [st.players[int(seat)].name, int(nums[seat])])
			for seat in nums:
				if int(nums[seat]) == top and top > 0:
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": top, "who": "PID_%d" % int(seat)})
			if int(nums.get(pid, -1)) == top:
				_do(ex, engine, entry, source, "PUT_COUNTER", {"name": "+1/+1", "n": 2, "self": true})
		"JESTER":
			var them := _seat(entry, p)
			if them < 0:
				return
			var hand := _in(engine, HAND, them)
			var pool: Array = hand + (_in(engine, LIB, them) if not AbilityExecutor.SearchEffects.cant(engine, pid) else [])
			if not person:
				pool.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
			var got: Variant = _pick_many(ex, engine, entry, pid, "jester", "Choose %d cards from %s's library and hand: that's their new hand" % [hand.size(), st.players[them].name], pool, hand.size(), true)
			if got == null:
				return
			var want: Array = []
			for o in hand:
				var there: GameObject = st.zones.move((o as GameObject).object_id, LIB, them)
				if there != null and (got as Array).has(o):
					want.append(there)
			want.append_array((got as Array).filter(func(o: GameObject) -> bool: return not hand.has(o)))
			engine.searched(pid, them)
			for o in want:
				st.zones.move((o as GameObject).object_id, HAND, them)
			engine.shuffle_library(them)
		"ULALEK":
			var mine := (st.stack as MagicStack).entries.filter(func(e: StackEntry) -> bool: return e.controller_id == pid and e.stack_id != entry.stack_id)
			var spells := mine.filter(func(e: StackEntry) -> bool: return e.kind == StackEntry.Kind.SPELL)
			## (the ones on top were put there last: the copies come out in the same order)
			for e in spells + mine.filter(func(o: StackEntry) -> bool: return o.kind != StackEntry.Kind.SPELL):
				_do(ex, engine, entry, source, "COPY_ENTRY", {"of": {"stack_id": (e as StackEntry).stack_id}})
		"X_BECOMES":
			var cast: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			if cast == null:
				return
			cast.ctx["x"] = int(p["n"])
			if cast.kind == StackEntry.Kind.SPELL and st.objects.has(cast.object_id):
				(st.objects[cast.object_id] as GameObject).x_paid = int(p["n"])
		"GARTH":
			if source == null or engine.cards == null:
				return
			var said: Array = source.marks.get("garth", [])
			var left := (p["names"] as Array).filter(func(n: Variant) -> bool: return not said.has(str(n)) and engine.cards.definition_for(str(n)) != null)
			if left.is_empty():
				return
			var pick := ex._ask(engine, entry, pid, "garth", "Choose a card name. You may cast a copy of that card.", left.map(func(n: Variant) -> Dictionary: return {"value": str(n), "label": str(n), "detail": engine.cards.definition_for(str(n)).mana_cost}))
			if pick.s == "paused":
				return
			var called := str(pick.value) if pick.s == "picked" else str(left.back())
			source.marks["garth"] = said + [called]
			var copy: GameObject = st.zones.make_spell_copy(pid, engine.cards.definition_for(called))
			(entry.ctx.get_or_add("loose_copies", []) as Array).append(copy.object_id)
			AbilityExecutor.PlayEffects._just(engine, entry, [copy.object_id])
		"GLUNTCH":
			var chosen: Array = []
			for i in 3:
				var open := _seats(engine, pid).filter(func(s: int) -> bool: return not chosen.has(s))
				if open.is_empty():
					break
				var who := ex._ask(engine, entry, pid, "gluntch_%d" % i, ["Who puts two +1/+1 counters on a creature they control?", "Who draws a card?", "Who creates two Treasure tokens?"][i],
					open.map(func(s: int) -> Dictionary: return {"value": s, "label": st.players[s].name, "detail": ""}))
				if who.s == "paused":
					return
				## (the bot takes the counters, or the card when a rival has nothing to put counters on)
				var bare := open.filter(func(s: int) -> bool: return s != pid and _creatures(engine, s).is_empty())
				chosen.append(int(who.value) if who.s == "picked" else int(bare[0] if i == 0 and not bare.is_empty() else open[0]))
			var herd := _creatures(engine, int(chosen[0]))
			var grown: Variant = _pick(ex, engine, entry, int(chosen[0]), "gluntch_on", "Put two +1/+1 counters on which creature you control?", herd, false, _best(engine, herd))
			if grown is String:
				return
			if grown != null:
				engine.add_counters(grown, "+1/+1", 2, int(chosen[0]))
			if chosen.size() > 1:
				_do(ex, engine, entry, source, "DRAW", {"n": 1, "who": "PID_%d" % int(chosen[1])})
			if chosen.size() > 2:
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"token": "Treasure", "count": 2, "for": "PID_%d" % int(chosen[2])})
		"CLARION":
			var shelf := _in(engine, LIB, pid) if not AbilityExecutor.SearchEffects.cant(engine, pid) else []
			var twins := func(o: GameObject) -> Array: return shelf.filter(func(c: GameObject) -> bool: return Query.called(c) == Query.called(o))
			var here := _of(engine, pid)
			## (a bot takes those it has another one of)
			here.sort_custom(func(a: GameObject, b: GameObject) -> bool: return (1 if (twins.call(a) as Array).is_empty() else 0) < (1 if (twins.call(b) as Array).is_empty() else 0))
			var five: Variant = _pick_many(ex, engine, entry, pid, "clarion", "Choose five permanents you control: you may put a card with the same name as each onto the battlefield", here, 5, true)
			if five == null:
				return
			var found: Array = []
			for i in (five as Array).size():
				var same: Array = (twins.call(five[i]) as Array).filter(func(c: GameObject) -> bool: return not found.has(c))
				var one: Variant = _pick(ex, engine, entry, pid, "clarion_get_%d" % i, "Put another %s onto the battlefield tapped?" % Query.called(five[i]), same.slice(0, 1), true)
				if one is String:
					return
				if one != null:
					found.append(one)
			engine.searched(pid, pid)
			for c in found:
				var on: GameObject = st.zones.move((c as GameObject).object_id, BF, pid)
				if on != null:
					engine.land_tapped(on)
			engine.shuffle_library(pid)
		"CLANS":
			var pack := _in(engine, LIB, pid).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"})) if not AbilityExecutor.SearchEffects.cant(engine, pid) else []
			if not person:
				var seen: Array = []
				var apart: Array = []
				pack.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				for o in pack:
					if not seen.has(Query.called(o)):
						seen.append(Query.called(o))
						apart.append(o)
				pack = apart
			var three: Variant = _pick_many(ex, engine, entry, pid, "clans", "Search for three creature cards with different names: one of them at random goes to your hand", pack, 3)
			if three == null:
				return
			engine.searched(pid, pid)
			_tell(engine, pid, "%s reveals %s." % [st.players[pid].name, _named(ex, engine, three)])
			var names := {}
			for o in three:
				names[Query.called(o)] = true
			if names.size() == 3:
				var lucky: GameObject = three[st.rng.randi_range(0, 2)]
				_tell(engine, pid, "%s goes to their hand." % ex._name_of(engine, lucky.object_id))
				st.zones.move(lucky.object_id, HAND, pid)
			engine.shuffle_library(pid)
		"SPELL_AWAY":
			AbilityExecutor.SwiftEffects._spell_out(engine, entry)
		"RAID_ANEW":
			var me := ex._own(engine, entry)
			if me == null or me.zone != BF:
				return
			var last: Dictionary = me.marks.get("raids", {})
			var before: Array = last.get("seats", []) if int(last.get("no", -1)) == st.players[pid].combats - 1 else []
			var foes := _seats(engine, pid).filter(func(s: int) -> bool: return s != pid and not before.has(s))
			if foes.is_empty():
				_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": [me.object_id]}})
				return
			var prey: int = foes[st.rng.randi_range(0, foes.size() - 1)]
			_tell(engine, pid, "%s has to attack %s this combat." % [ex._name_of(engine, me.object_id), st.players[prey].name])
			_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": ["Must attack seat %d" % prey], "duration": "END_OF_COMBAT"})
		"EITHER_SHOWN":
			var shelf_top := _in(engine, LIB, pid).slice(0, 1)
			var held := _in(engine, HAND, pid)
			var opts: Array = _options_of(ex, engine, held)
			if not shelf_top.is_empty():
				opts.push_front({"value": 0, "label": "The top card of your library", "detail": ""})
			if opts.is_empty():
				return
			var show := ex._ask(engine, entry, pid, "either_%d" % entry.cursor, "Reveal which card? A creature card goes onto the battlefield.", opts)
			if show.s == "paused":
				return
			var big := _best(engine, held.filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"})))
			var id := int(show.value) if show.s == "picked" else (big.object_id if big != null else 0)
			var card: GameObject = st.objects.get(id) if id > 0 else (shelf_top[0] if not shelf_top.is_empty() else held[0])
			_tell(engine, pid, "%s reveals %s." % [st.players[pid].name, ex._name_of(engine, card.object_id)])
			if _like(card, card, {"type": "creature"}):
				st.zones.move(card.object_id, BF, pid)


## "That player may choose any number of tapped blue creatures they control and pay {4} for each creature chosen this way. If the player does,
## untap those creatures."
static func _wake_paid(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var seats: Array = ex._players_for(engine, entry, "TRIGGER_PLAYER")
	if seats.is_empty():
		return
	var who := int(seats[0])
	var asleep := _creatures(engine, who).filter(func(o: GameObject) -> bool: return o.tapped and _like(o, source, p["query"]))
	var woken: Array = []
	var price := ManaCost.new()
	while true:
		var next := ManaCost.new()
		next.absorb(price)
		next.absorb(ManaCost.parse(str(p["cost"])))
		var open := asleep.filter(func(o: GameObject) -> bool: return not woken.has(o))
		## (a bot wakes its best one and keeps the rest of its mana)
		if open.is_empty() or not KeywordEffects._can_pay(engine, who, next, 0) or (not woken.is_empty() and not engine.interactive_seats.has(who)):
			break
		var one: Variant = _pick(ex, engine, entry, who, "wake_%d" % woken.size(), "Untap which creature for %s? (%d chosen)" % [str(p["cost"]), woken.size()], open, true, _best(engine, open))
		if one is String:
			return
		if one == null:
			break
		woken.append(one)
		price = next
	if not woken.is_empty() and KeywordEffects._pay(engine, who, price, 0):
		_do(ex, engine, entry, source, "UNTAP_EACH", {"query": {"ids": _ids(woken)}})


## "Choose two cards in your hand drawn this turn. For each of those cards, pay 4 life or put the card on top of your library."
static func _sylvan(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int, life: int) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var fresh := _in(engine, HAND, pid).filter(func(o: GameObject) -> bool: return int(o.marks.get("drawn_turn", -1)) == st.turn_number)
	if not engine.interactive_seats.has(pid):
		fresh.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) < _worth(engine, b))
	var some: Variant = _pick_many(ex, engine, entry, pid, "sylvan", "Choose %d cards you drew this turn: each costs %d life or goes back on top (the second one above the first)" % [n, life], fresh, n, true)
	if some == null:
		return
	var back: Array = []
	var kept := 0
	for o in some:
		var able := KeywordEffects._can_pay(engine, pid, ManaCost.new(), life * (kept + 1)) and (engine.interactive_seats.has(pid) or st.players[pid].life > 25)
		var how := KeywordEffects._pay_question(ex, engine, entry, pid, "sylvan_%d" % (o as GameObject).object_id, "Pay %d life to keep %s? (No puts it on top of your library.)" % [life, ex._name_of(engine, (o as GameObject).object_id)], able)
		if how == "paused":
			return
		if how == "yes":
			kept += 1
		else:
			back.append(o)
	for _i in kept:
		KeywordEffects._pay(engine, pid, ManaCost.new(), life)
	for o in back:
		st.zones.move((o as GameObject).object_id, LIB, pid)


## "Target opponent chooses a card in your graveyard. You may pay {G}. If you do, repeat this process except that opponent can't choose a card
## already chosen for ~. Then put the last chosen card into your hand."
static func _lore(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var them := _seat(entry, p)
	var pid := entry.controller_id
	var yard := _in(engine, GY, pid)
	var named: Array = []
	var price := ManaCost.new()
	while them >= 0:
		var open := yard.filter(func(o: GameObject) -> bool: return not named.has(o))
		if open.is_empty():
			break
		var one: Variant = _pick(ex, engine, entry, them, "lore_%d" % named.size(), "Choose a card in %s's graveyard. The last one chosen goes to their hand" % engine.state.players[pid].name, open, false, _best(engine, open, false))
		if one is String:
			return
		named.append(one)
		var next := ManaCost.new()
		next.absorb(price)
		next.absorb(ManaCost.parse(str(p["cost"])))
		if open.size() < 2 or not KeywordEffects._can_pay(engine, pid, next, 0):
			break
		var again := KeywordEffects._pay_question(ex, engine, entry, pid, "lore_pay_%d" % named.size(), "%s was chosen. Pay %s to have another card chosen instead?" % [ex._name_of(engine, (one as GameObject).object_id), str(p["cost"])], true)
		if again == "paused":
			return
		if again != "yes":
			break
		price = next
	if named.is_empty() or (not price.is_zero() and not KeywordEffects._pay(engine, pid, price, 0)):
		return
	engine.state.zones.move((named.back() as GameObject).object_id, HAND, pid)


## "Each player sacrifices the creature they control with the greatest mana value unless they pay that creature's mana cost. ..."
static func _tariff(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var doomed: Array = []
	var bills: Array = []
	for seat in _seats(engine, engine.state.active_player_id):
		var mine := _creatures(engine, int(seat))
		if mine.is_empty():
			continue
		var top: int = mine.map(func(o: GameObject) -> int: return RulesEngine.mana_value(o)).max()
		var tied := mine.filter(func(o: GameObject) -> bool: return RulesEngine.mana_value(o) == top)
		var one: Variant = _pick(ex, engine, entry, int(seat), "tariff_%d" % int(seat), "Several of your creatures have the greatest mana value: which one is it about?", tied, false, _best(engine, tied, false)) if tied.size() > 1 else tied[0]
		if one is String:
			return
		## (a creature without a mana cost can't be paid for, CR 118.6)
		var def := (one as GameObject).definition as CardDefinition
		var cost := ManaCost.parse(def.mana_cost) if def != null and not (one as GameObject).face_down else ManaCost.new()
		var able := def != null and def.mana_cost != "" and not (one as GameObject).face_down and KeywordEffects._can_pay(engine, int(seat), cost, 0)
		var how := KeywordEffects._pay_question(ex, engine, entry, int(seat), "tariff_pay_%d" % int(seat), "Pay %s for %s? (No sacrifices it.)" % [def.mana_cost if def != null else "", ex._name_of(engine, (one as GameObject).object_id)], able)
		if how == "paused":
			return
		if how == "yes":
			bills.append([int(seat), cost, one])
		else:
			doomed.append(one)
	for bill in bills:
		if not KeywordEffects._pay(engine, int(bill[0]), bill[1], 0):
			doomed.append(bill[2])
	for o in doomed:
		if engine.can_be_sacrificed(o):
			engine.state.zones.sacrifice((o as GameObject).object_id)


## "Exile any number of cards from your hand face down. Put that many cards from the top of your library into your hand. Then look at the
## exiled cards and put them on top of your library in any order."
static func _scroll_rack(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has("racked"):
		var hand := _in(engine, HAND, pid)
		if not engine.interactive_seats.has(pid):
			## (a bot trades what it can't cast for a while)
			var lands := _of(engine, pid).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "land"})).size()
			hand = hand.filter(func(o: GameObject) -> bool: return RulesEngine.mana_value(o) > lands + 1)
		var out: Variant = _pick_many(ex, engine, entry, pid, "rack", "Exile which cards from your hand? As many come from the top of your library, and these go on top of it", hand, hand.size())
		if out == null:
			return
		var away: Array = []
		for o in out:
			var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, pid)
			if gone != null:
				gone.face_down = true
				gone.marks["looker"] = pid
				away.append(gone.object_id)
		entry.ctx["racked"] = away
		for o in _in(engine, LIB, pid).slice(0, away.size()):
			st.zones.move((o as GameObject).object_id, HAND, pid)
	var there: Array = (entry.ctx["racked"] as Array).filter(func(id: Variant) -> bool: return st.objects.has(int(id)))
	for i in range(there.size() - 1, -1, -1):
		var back: GameObject = st.zones.move(int(there[i]), LIB, pid)
		if back != null:
			back.face_down = false
	if not there.is_empty():
		entry.ctx["racked"] = []
		entry.ctx["rack_n"] = there.size()
	_do(ex, engine, entry, source, "REORDER_TOP", {"n": int(entry.ctx.get("rack_n", 0))})
