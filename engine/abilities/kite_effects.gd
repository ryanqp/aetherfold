extends "res://engine/abilities/doing.gd"
## Carries out what KiteWords and KiteLines (engine/cards/) read. Effect kinds:
##   CALAMITY {most, link}   you exile cards off your library for as long as you like; `link`: their total mana value is at most that
##   HOARD {mv}              nonland cards off your library come to your hand for as long as they cost that much, 1 damage to you for each
##   TRADE_IN {target}       that permanent goes to the bottom of your library for the next card that shares a card type with it
##   ERUPT                   a card off your library is exiled for each target, and its mana value dealt to it
##   WARP {who, waves}       those players' permanents are shuffled into their libraries, and as many cards off the top come, one wave after another
##   VAULT {n}               you look at the next n cards for as long as you pay life; the last ones end up on top of the shuffled library
##   YARD_EACH {query}       a card out of each player's graveyard, chosen by you, comes to you
##   ODD_COPY {least}        a copy of a random one of the cards exiled, when there are that many: the one "PICKED"
##   GUESS_TOPS              each player names a card and reveals the top card of their library: to their hand, or to the bottom
##   THEY_PICK {query}       that player chooses a card in your graveyard for you to put onto the battlefield
##   NAMELESS {target}       the player who controlled it exiles the cards with its name from their hand and graveyard
##   NAMES_OUT {target}      cards named like the exiled ones are exiled from that player's graveyard, hand and library
##   SIDES                   ~ may join the attack of the player who attacks, under their control until end of combat
##   JUXTAPOSE {target, kinds}   you and that player exchange the one with the greatest mana value of each kind
##   NEXT_KIN                a creature card of yours cheaper than the creature that died comes from your hand or the command zone
##   WELD {a, b}             an artifact is sacrificed while an artifact card comes back
##   MARK_OUT {target, name} it's exiled with that counter on the card;  HIT_LIST {name, n}: whoever owns that many such cards loses
##   PHANTASM                ~ is shuffled into its owner's library and the next card with its name comes out
##   DUBIOUS {target}        that player may take one of the exiled cards, you get the others
##   DRESS_UP                an Aura out of your hand or graveyard for each token just made
##   ITH {target}            that player pays life for a random card of their hand or discards it
##   FLIPS {most, hurt}      up to that many coins: cards, damage, or free spells after five wins
##   DOUBLE_OR_NOTHING {target}   coins against that player, for twice the life each time
##   DILEMMA {n}             each opponent is silent or snitches: damage when all are silent, when all snitch, or for the silent ones
##   NEXT_BLOW {twice}       the next combat damage of the creature the trigger is about is doubled or prevented
##   GREY_SHELF {n}          the spell the trigger is about goes to exile with that many time counters as it resolves
##   FEATHERED {cost}        that spell is copied for each other creature you pay for
##   AMBASSADOR              a card of that player's library may come to you when it's a creature they don't name
##   ONE_OF_EACH {filter}    you choose one of the exiled cards of each opponent;  ONE_BARRED: an opponent takes one out
##   ON_LOAN {step, whose}   what just came is exiled then, or whenever it would leave the battlefield
##   ANNIHILATE {name}       ~ and all creatures and planeswalkers up to its counters, on the battlefield and in graveyards, are exiled
##   SANITY {target}         that player and you share out their hand card by card
##   OWNERS_BLEED            whoever owns a spell cast this way loses its mana value in life
##   SPOTLIGHT               each opponent lends you a creature or lets you draw
##   CAST_OUT {slots}        their controllers sacrifice those for the top card of their library
##   ASSIMILATE {target | cards | tops | home}   a card comes under your control as a Borg artifact creature with a +1/+1 counter (`tops`: one of the
##                           first creature cards off those players' libraries); `home`: what ~ assimilated is exiled and goes back to its owner
##   SHARE_ACTS {target, self | each, loose}   those gain the activated abilities of the target this turn; `loose`: mana of that color pays for any color
##   KEY_COUNTERS {target, words}   ~ gets a counter of each of those keywords that creature has and ~ hasn't
##   SHARES {words}          ~ gets +1/+1 for each 1 just rolled, those keywords for 2 and up, and double strike for doubles
##   VICTOR {now}            a +1/+1 counter on the creature ~ enchanted (`now`: remembers which) when the one it fought was destroyed at end of combat
##   LAND_OR_NOT {link}      you choose land or nonland; `link`: land
## Amounts (`value`): IF_SMALL {mv, n}, HOLDERS, BURNED, NAMED_IN_HAND {target, per}, LANDS_BEHIND, KINDS_LEFT, PRIME {of}, SNOWED {spare}.
## What a trigger's `only_when` asks (`lets`): first_of [queries]: the spell is the first like one of those its player cast this turn.
## No class_name: preload it (IbisEffects.KiteEffects).

const LinnetEffects := preload("res://engine/abilities/linnet_effects.gd")

const KINDS := ["CALAMITY", "HOARD", "TRADE_IN", "ERUPT", "WARP", "VAULT", "YARD_EACH", "ODD_COPY", "GUESS_TOPS", "THEY_PICK", "NAMELESS", "NAMES_OUT", "SIDES", "JUXTAPOSE",
	"NEXT_KIN", "WELD", "MARK_OUT", "HIT_LIST", "PHANTASM", "DUBIOUS", "DRESS_UP", "ITH", "FLIPS", "DOUBLE_OR_NOTHING", "DILEMMA", "NEXT_BLOW", "GREY_SHELF", "FEATHERED",
	"AMBASSADOR", "ONE_OF_EACH", "ONE_BARRED", "ON_LOAN", "ANNIHILATE", "SANITY", "OWNERS_BLEED", "SPOTLIGHT", "CAST_OUT", "ASSIMILATE", "SHARE_ACTS", "KEY_COUNTERS",
	"SHARES", "VICTOR", "LAND_OR_NOT"]


static func handles(kind: String) -> bool:
	return kind in KINDS or LinnetEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if LinnetEffects.handles(str(fx.kind)):
		LinnetEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var them := int(entry.ctx.get("player_id", -1))
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"CALAMITY":
			_calamity(ex, engine, entry, source, p, key)
		"HOARD":
			var got := 0
			while true:
				var card: GameObject = null
				while card == null and not _in(engine, LIB, pid).is_empty():
					var top: GameObject = st.zones.move((_in(engine, LIB, pid)[0] as GameObject).object_id, EX, pid)
					if top != null and not (top.definition as CardDefinition).is_land():
						card = top
				if card == null:
					break
				var worth := RulesEngine.mana_value(card)
				st.zones.move(card.object_id, HAND, pid)
				got += 1
				if worth < int(p["mv"]):
					break
			if got > 0:
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": got, "who": "CONTROLLER"})
		"TRADE_IN":
			var given := _target(engine, entry, p)
			if given == null or given.zone != BF:
				return
			var kinds := _types_now(given)
			engine.put_library_bottom(given.object_id, given.owner_id)
			var dug := _dig(ex, engine, pid, func(o: GameObject) -> bool: return kinds.any(func(k: String) -> bool: return _is_kind(o, k)))
			if dug[0] != null and ((dug[0] as GameObject).definition as CardDefinition).is_permanent_type():
				st.zones.move((dug[0] as GameObject).object_id, BF, pid)
			_bottom(engine, pid, dug[1], true)
		"ERUPT":
			var run: Dictionary = entry.ctx.get_or_add(key, {"at": 0, "ids": []})
			while int(run["at"]) < entry.targets.size():
				var i := int(run["at"])
				run["at"] = i + 1
				if int(entry.targets[i]) == TargetingManager.NO_TARGET:
					continue
				for card in _exile_tops(ex, engine, entry, source, "CONTROLLER", 1):
					(run["ids"] as Array).append((card as GameObject).object_id)
					_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": RulesEngine.mana_value(card), "target": i})
		"WARP":
			_warp(ex, engine, entry, p)
		"VAULT":
			_vault(ex, engine, entry, int(p["n"]), key)
		"YARD_EACH":
			var raised: Array = []
			for seat in _seats(engine, pid):
				var lot := _by_worth(engine, _in(engine, GY, int(seat)).filter(func(o: GameObject) -> bool: return Query._matches(o, ex._ref(entry, source), p["query"])), true)
				var best: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(seat)], "Choose a card in %s graveyard to put onto the battlefield under your control." % ("your" if int(seat) == pid else st.players[int(seat)].name + "'s"), lot, false)
				if best is String:
					return
				if best != null:
					raised.append(best)
			for o in raised:
				st.zones.move((o as GameObject).object_id, BF, pid)
		"ODD_COPY":
			var pile := _exiled(engine, entry, true)
			entry.ctx["picked_ids"] = []
			if pile.size() < int(p["least"]):
				return
			var model: GameObject = pile[st.rng.randi_range(0, pile.size() - 1)]
			entry.ctx["picked_ids"] = [model.object_id]
			_do(ex, engine, entry, source, "COPY_CARD", {"cards": "PICKED"})
			entry.ctx["picked_ids"] = [(entry.ctx.get("loose_copies", []) as Array).back()]
			_tell(engine, pid, "%s is copied." % ex._name_of(engine, model.object_id))
		"GUESS_TOPS":
			_guess_tops(ex, engine, entry, key)
		"THEY_PICK":
			if them < 0:
				return
			var mine := _by_worth(engine, _in(engine, GY, pid).filter(func(o: GameObject) -> bool: return Query._matches(o, ex._ref(entry, source), p["query"])), false)
			var back: Variant = _pick(ex, engine, entry, them, key, "Choose a card in %s's graveyard. They put it onto the battlefield." % st.players[pid].name, mine, false)
			if back is String or back == null:
				return
			var landed: GameObject = st.zones.move((back as GameObject).object_id, BF, pid)
			entry.ctx["last_moved"] = landed.object_id if landed != null else 0
		"NAMELESS":
			var called := AbilityExecutor.SearchEffects._name_meant(engine, entry, source, "TARGET_%d" % int(p["target"]))
			var seat := ex._target_was(entry, int(p["target"]), "controller", -1)
			if called == "" or seat < 0:
				return
			AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects._show_hand(ex, engine, seat)
			for o in (_in(engine, HAND, seat) + _in(engine, GY, seat)).filter(func(c: GameObject) -> bool: return _like(c, source, {"name": called.to_lower()})):
				st.zones.move((o as GameObject).object_id, EX, seat)
		"NAMES_OUT":
			var foe := _seat(entry, p)
			if foe < 0:
				return
			var names := _exiled(engine, entry, true).map(func(o: GameObject) -> String: return Query.called(o).to_lower())
			var deck: Array = AbilityExecutor.SearchEffects.open(engine, pid, foe)
			for o in (_in(engine, GY, foe) + _in(engine, HAND, foe) + _in(engine, LIB, foe).filter(func(c: GameObject) -> bool: return deck.has(c.object_id))):
				if names.any(func(n: String) -> bool: return _like(o, source, {"name": n})):
					st.zones.move((o as GameObject).object_id, EX, foe)
			engine.searched(pid, foe)
			engine.shuffle_library(foe)
		"SIDES":
			_sides(ex, engine, entry, source, them, key)
		"JUXTAPOSE":
			_juxtapose(ex, engine, entry, _seat(entry, p), p["kinds"], key)
		"NEXT_KIN":
			var heirs := (_in(engine, HAND, pid) + _in(engine, EngineEnums.ZoneId.COMMAND, pid)).filter(func(o: GameObject) -> bool:
				return o.owner_id == pid and _is_kind(o, "creature") and RulesEngine.mana_value(o) < int(entry.ctx.get("mv", 0)))
			var heir: Variant = _pick(ex, engine, entry, pid, key, "Put a creature card with lesser mana value onto the battlefield?", _by_worth(engine, heirs, true), true)
			if heir is String or heir == null:
				return
			var now: GameObject = st.zones.move((heir as GameObject).object_id, BF, pid)
			entry.ctx["last_moved"] = now.object_id if now != null else 0
		"WELD":
			var old := _target(engine, entry, p, "a")
			var card := _target(engine, entry, p, "b")
			if old == null or card == null or old.zone != BF or card.zone != GY or card.owner_id != old.controller_id:
				return
			var owner := old.controller_id
			if engine.can_be_sacrificed(old):
				st.zones.sacrifice(old.object_id)
			st.zones.move(card.object_id, BF, owner)
		"MARK_OUT":
			var out := _target(engine, entry, p)
			if out == null or out.zone != BF:
				return
			var gone: GameObject = st.zones.move(out.object_id, EX, out.owner_id)
			if gone != null and gone.zone == EX and not gone.is_token:
				engine.add_counters(gone, str(p["name"]), 1, pid)
		"HIT_LIST":
			if them >= 0 and _in(engine, EX, them).filter(func(o: GameObject) -> bool: return o.owner_id == them and int(o.counters.get(str(p["name"]), 0)) > 0).size() >= int(p["n"]):
				_do(ex, engine, entry, source, "LOSE_GAME", {"who": "PID_%d" % them})
		"PHANTASM":
			if source == null or source.zone != BF:
				return
			var home := source.owner_id
			var name := (source.definition as CardDefinition).name
			st.zones.move(source.object_id, LIB, home)
			engine.shuffle_library(home)
			var found := _dig(ex, engine, home, func(o: GameObject) -> bool: return _like(o, null, {"name": name.to_lower()}))
			if found[0] != null:
				st.zones.move((found[0] as GameObject).object_id, BF, home)
			for o in found[1]:
				st.zones.move((o as GameObject).object_id, GY, home)
		"DUBIOUS":
			var both := _by_worth(engine, _exiled(engine, entry, true), true)
			var rival := _seat(entry, p)
			var one: Variant = _pick(ex, engine, entry, rival, key, "Put one of the exiled cards onto the battlefield under your control?", both, true) if rival >= 0 else null
			if one is String:
				return
			for o in both:
				st.zones.move((o as GameObject).object_id, BF, rival if o == one else pid)
		"DRESS_UP":
			_dress_up(ex, engine, entry, key)
		"ITH":
			_ith(ex, engine, entry, _seat(entry, p), key)
		"FLIPS":
			_flips(ex, engine, entry, p, key)
		"DOUBLE_OR_NOTHING":
			_double_or_nothing(ex, engine, entry, source, _seat(entry, p), key)
		"DILEMMA":
			_dilemma(ex, engine, entry, source, p["n"], key)
		"NEXT_BLOW":
			var hitter := int(entry.ctx.get("object_id", 0))
			if not st.objects.has(hitter):
				return
			if bool(p["twice"]):
				(st.objects[hitter] as GameObject).marks["next_doubled"] = {"turn": st.turn_number, "used_in": -1, "combat": true}
			else:
				_do(ex, engine, entry, source, "SHIELD", {"from": {"it": true}, "to": {"object": {}, "player": "ANY"}, "combat": true, "once": true})
		"GREY_SHELF":
			var spell: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(entry.ctx.get("spell_stack_id", 0)))
			if spell != null:
				spell.ctx["shelf"] = int(p["n"])
		"FEATHERED":
			_feathered(ex, engine, entry, source, str(p["cost"]), key)
		"AMBASSADOR":
			_ambassador(ex, engine, entry, them, key)
		"ONE_OF_EACH":
			var chosen: Array = []
			for foe2 in _seats(engine, pid):
				if int(foe2) == pid:
					continue
				var list := _by_worth(engine, _exiled(engine, entry, true).filter(func(o: GameObject) -> bool: return o.owner_id == int(foe2) and Query._matches(o, ex._ref(entry, source), p["filter"])), true)
				var its: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(foe2)], "Choose one of %s's exiled cards to play later." % st.players[int(foe2)].name, list, false)
				if its is String:
					return
				if its != null:
					chosen.append(its)
			entry.ctx["picked_ids"] = _ids(chosen)
		"ONE_BARRED":
			var nonland := _by_worth(engine, _exiled(engine, entry, true).filter(func(o: GameObject) -> bool: return not (o.definition as CardDefinition).is_land()), true)
			var barred: Variant = _pick(ex, engine, entry, engine.next_opponent(pid), key, "Choose a card %s can't cast this way." % st.players[pid].name, nonland, false)
			if barred is String:
				return
			entry.ctx["picked_ids"] = _ids(nonland.filter(func(o: GameObject) -> bool: return o != barred))
		"ON_LOAN":
			for id in entry.ctx.get("moved_ids", []):
				var guest: GameObject = st.objects.get(int(id))
				if guest != null and guest.zone == BF:
					guest.marks["exile if it would leave"] = true
					AbilityExecutor.SwiftEffects._at_step(engine, entry, str(p["step"]), str(p["whose"]), guest.object_id, "EXILE")
		"ANNIHILATE":
			var most := ex._value(engine, entry, source, {"expr": "SELF_COUNTERS", "name": str(p["name"])})
			var doomed := _bf(engine)
			for seat3 in st.players.size():
				doomed.append_array(_in(engine, GY, seat3))
			doomed = doomed.filter(func(o: GameObject) -> bool: return (_is_kind(o, "creature") or _is_kind(o, "planeswalker")) and RulesEngine.mana_value(o) <= most)
			if source != null and source.zone == BF and not doomed.has(source):
				doomed.append(source)
			for o in doomed:
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		"SANITY":
			_sanity(ex, engine, entry, _seat(entry, p), key)
		"OWNERS_BLEED":
			for row in entry.ctx.get("cast_now", []):
				if int(row["mv"]) > 0:
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": int(row["mv"]), "who": "PID_%d" % int(row["owner"])})
		"SPOTLIGHT":
			_spotlight(ex, engine, entry, source, key)
		"ASSIMILATE":
			_assimilate(ex, engine, entry, source, p, key)
		"SHARE_ACTS":
			var teacher := _target(engine, entry, p)
			if teacher == null or teacher.zone != BF:
				return
			var before := st.effects.size()
			_do(ex, engine, entry, source, "PUMP", {"power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN"}.merged({"self": true} if bool(p.get("self", false)) else {"each": p.get("each", {})}))
			if st.effects.size() <= before:
				return
			for a in engine.layers.abilities_for(st, teacher):
				var ab := a as Ability
				if ab == null or ab.unparsed or not ab.kind in [&"ACTIVATED", &"MANA"]:
					continue
				var got := LayerManager.copy_ability(ab, "%s@%d" % [str(ab.ability_id), st.next_timestamp])
				got.granted = true
				if p.has("loose"):
					got.restrictions = Array(got.restrictions) + [{"loose": str(p["loose"])}]
				(st.effects.back() as ContinuousEffect).add_abilities.append(got)
			engine.layers.forget_grants()
		"KEY_COUNTERS":
			var model := _target(engine, entry, p)
			if model == null or source == null or source.zone != BF:
				return
			for word in p["words"]:
				var kw := str(word).substr(0, 1).to_upper() + str(word).substr(1)
				if engine.has_keyword(model, kw) and not engine.has_keyword(source, kw):
					engine.add_counters(source, str(word), 1, pid)
		"SHARES":
			var rolls: Array = entry.ctx.get("rolls", [])
			var gets: Array = []
			for n in rolls:
				if int(n) >= 2 and int(n) - 2 < (p["words"] as Array).size():
					var said := str(p["words"][int(n) - 2])
					gets.append(said.substr(0, 1).to_upper() + said.substr(1))
			if rolls.size() == 2 and int(rolls[0]) == int(rolls[1]):
				gets.append("Double strike")
			var ones := rolls.filter(func(n: Variant) -> bool: return int(n) == 1).size()
			_do(ex, engine, entry, source, "PUMP", {"self": true, "power": ones, "toughness": ones, "keywords": gets, "duration": "END_OF_TURN"})
		"VICTOR":
			if bool(p.get("now", false)):
				entry.ctx["victor"] = source.attached_to if source != null else 0
				return
			var winner: GameObject = st.objects.get(int(entry.ctx.get("victor", 0)))
			if winner != null and winner.zone == BF and st.felled.has([int(entry.ctx.get("object_id", 0)), st.turn_number]):
				engine.add_counters(winner, "+1/+1", 1, pid)
		"LAND_OR_NOT":
			var side := ex._ask(engine, entry, pid, key, "Which kind do you look for?", [{"value": "land", "label": "Land"}, {"value": "nonland", "label": "Nonland"}])
			if side.s == "paused":
				return
			## (a bot wants land up to its fifth one)
			entry.choices[str(p["link"])] = str(side.value) == "land" if side.s == "picked" else _of(engine, pid).filter(func(o: GameObject) -> bool: return _is_kind(o, "land")).size() < 5
		"CAST_OUT":
			var payers: Array = []
			for i in p["slots"]:
				var it := _target(engine, entry, {"target": int(i)})
				if it != null and it.zone == BF and engine.can_be_sacrificed(it):
					payers.append(it.controller_id)
					st.zones.sacrifice(it.object_id)
			for seat4 in payers:
				var tops := _in(engine, LIB, int(seat4))
				if tops.is_empty():
					continue
				var shown: GameObject = tops[0]
				_tell(engine, int(seat4), "%s reveals %s." % [st.players[int(seat4)].name, ex._name_of(engine, shown.object_id)])
				if (shown.definition as CardDefinition).is_permanent_type():
					st.zones.move(shown.object_id, BF, int(seat4))


# --- What they share ----------------------------------------------------------------------------------------------------------------------------


# --- One by one ---------------------------------------------------------------------------------------------------------------------------------

static func _calamity(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var pid := entry.controller_id
	var most := int(p["most"])
	var run: Dictionary = entry.ctx.get_or_add(key, {"ids": [], "mv": 0})
	while not _in(engine, LIB, pid).is_empty():
		var n: int = (run["ids"] as Array).size()
		var ans := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, n], "Exile the top card of your library? Total mana value so far: %d (at most %d, or you can't cast any of them)." % [int(run["mv"]), most], run["ids"])
		if ans.s == "paused":
			return
		if not (bool(ans.value) if ans.s == "picked" else int(run["mv"]) <= most - 4):
			break
		for card in _exile_tops(ex, engine, entry, source, "CONTROLLER", 1):
			(run["ids"] as Array).append((card as GameObject).object_id)
			run["mv"] = int(run["mv"]) + RulesEngine.mana_value(card)
	entry.ctx["all_exiled"] = (run["ids"] as Array).duplicate()
	entry.choices[str(p["link"])] = int(run["mv"]) <= most


static func _warp(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var st := engine.state
	var seats := _seats(engine, st.active_player_id).filter(func(i: int) -> bool: return ex._players_for(engine, entry, str(p["who"])).has(i))
	var many := {}
	var all := _in(engine, BF, 0)
	for seat in seats:
		var own := all.filter(func(o: GameObject) -> bool: return o.owner_id == int(seat) and not o.phased_out)
		many[seat] = own.size()
		for o in own:
			st.zones.move((o as GameObject).object_id, LIB, int(seat))
	var tops := {}
	for seat in seats:
		engine.shuffle_library(int(seat))
		tops[seat] = _in(engine, LIB, int(seat)).slice(0, int(many[seat]))
		_tell(engine, int(seat), "%s reveals %s." % [st.players[int(seat)].name, _named(ex, engine, tops[seat])])
	for wave in p["waves"]:
		st.move_group += 1
		for seat in seats:
			for o in tops[seat]:
				if (o as GameObject).zone == LIB and Query._matches(o, o, wave):
					st.zones.move((o as GameObject).object_id, BF, int(seat))
	for seat in seats:
		## (a card that moved is a new object there: what's still in the library stayed)
		_bottom(engine, int(seat), (tops[seat] as Array).filter(func(o: GameObject) -> bool: return st.zones.get_zone(LIB, int(seat)).object_ids.has(o.object_id)), str(p.get("order", "")) == "RANDOM")


static func _vault(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, n: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var run: Dictionary = entry.ctx.get_or_add(key, {"turns": 0, "done": false})
	while not bool(run["done"]):
		var now := _in(engine, LIB, pid).slice(0, n)
		if st.players[pid].life < 1 or now.is_empty():
			break
		var ans := ex._ask_yes_no(engine, entry, pid, "%s_%d" % [key, int(run["turns"])], "You look at %s. Pay 1 life to put them on the bottom and look at the next %d? (These end up on top otherwise.)" % [_named(ex, engine, now), n], _ids(now))
		if ans.s == "paused":
			return
		if ans.s != "picked" or not bool(ans.value):
			break
		run["turns"] = int(run["turns"]) + 1
		engine.pay_life(pid, 1)
		## (the library is shuffled in the end, so their order doesn't matter)
		_bottom(engine, pid, now, false)
	run["done"] = true
	var last: Variant = AbilityExecutor.PileEffects._ordered(ex, engine, entry, pid, _in(engine, LIB, pid).slice(0, n), "ANY", "TOP")
	if last == null:
		return
	engine.shuffle_library(pid)
	var lib: Zone = st.zones.get_zone(LIB, pid)
	for o in last:
		lib.object_ids.erase((o as GameObject).object_id)
	for i in range((last as Array).size() - 1, -1, -1):
		lib.object_ids.push_front((last[i] as GameObject).object_id)


static func _guess_tops(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var said := {}
	for seat in _seats(engine, entry.controller_id):
		var name: Variant = AbilityExecutor.NameEffects.ask(ex, engine, entry, int(seat), "%s_%d" % [key, int(seat)], ex._name_of(engine, entry.source_id), {}, "OWN_LIBRARY")
		if name == null:
			return
		said[seat] = str(name)
		_tell(engine, int(seat), "%s names %s." % [st.players[int(seat)].name, str(name)])
	for seat in said:
		var deck := _in(engine, LIB, int(seat))
		if deck.is_empty():
			continue
		var top: GameObject = deck[0]
		var right := _like(top, null, {"name": str(said[seat]).to_lower()})
		_tell(engine, int(seat), "%s reveals %s: %s." % [st.players[int(seat)].name, ex._name_of(engine, top.object_id), "it goes to their hand" if right else "it goes to the bottom"])
		if right:
			st.zones.move(top.object_id, HAND, int(seat))
		else:
			_bottom(engine, int(seat), [top], false)


## "~ is attacking that player or planeswalker": it joins, tapped as it is, and wasn't declared as an attacker (CR 508.4).
static func _sides(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, them: int, key: String) -> void:
	var st := engine.state
	if source == null or source.zone != BF or source.controller_id != entry.controller_id or them < 0 or not (st.combat is CombatState):
		return
	var cs := st.combat as CombatState
	var spots := {}
	for id in cs.attacker_ids:
		var walker: GameObject = RulesEngine.AttackTargets.thing(engine, int(id))
		var where := ex._name_of(engine, walker.object_id) if walker != null else st.players[RulesEngine.AttackTargets.player_of(engine, int(id))].name
		if not spots.has(where):
			spots[where] = int(id)
	var options: Array = spots.keys().map(func(w: Variant) -> Dictionary: return {"value": int(spots[w]), "label": "Attack %s" % str(w), "detail": ""})
	if options.is_empty():
		return
	## (a bot keeps it: with two players it could only be made to attack its own side)
	var ans := ex._ask(engine, entry, entry.controller_id, key, "Let %s have %s until end of combat? Choose what it attacks." % [st.players[them].name, ex._name_of(engine, source.object_id)], options, true)
	if ans.s != "picked":
		return
	if AbilityExecutor.Holding.give(engine, entry, source, them, {"until": "COMBAT"}):
		AbilityExecutor.Holding.settle(engine)
		cs.join(source.object_id, int(ans.value))


static func _juxtapose(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, them: int, kinds: Array, key: String) -> void:
	for i in range(int(entry.ctx.get(key, 0)), kinds.size()):
		var two: Array = []
		for seat in [entry.controller_id, them]:
			var list := _of(engine, int(seat)).filter(func(o: GameObject) -> bool: return _is_kind(o, str(kinds[i])))
			var top: int = list.map(func(o: GameObject) -> int: return RulesEngine.mana_value(o)).max() if not list.is_empty() else 0
			var one: Variant = _pick(ex, engine, entry, int(seat), "%s_%d_%d" % [key, i, int(seat)], "Which %s do you exchange?" % str(kinds[i]),
				_by_worth(engine, list.filter(func(o: GameObject) -> bool: return RulesEngine.mana_value(o) == top), false), false) if int(seat) >= 0 else null
			if one is String:
				return
			two.append(one)
		if two[0] != null and two[1] != null:
			AbilityExecutor.Holding.exchange(engine, entry, two[0], two[1], "")
			AbilityExecutor.Holding.settle(engine)
		entry.ctx[key] = i + 1


static func _dress_up(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var worn := {}
	for id in entry.ctx.get("created_ids", []):
		var token: GameObject = st.objects.get(int(id))
		if token == null or token.zone != BF:
			continue
		var auras := (_in(engine, HAND, pid) + _in(engine, GY, pid)).filter(func(o: GameObject) -> bool:
			return _like(o, token, {"subtype": "Aura"}) and not worn.values().has(o) and AbilityExecutor.AttachEffects.may_be_on(engine, o, token.object_id, pid))
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(id)], "Put an Aura onto the battlefield attached to %s?" % ex._name_of(engine, token.object_id), _by_worth(engine, auras, true), true)
		if one is String:
			return
		if one != null:
			worn[token.object_id] = one
	for host in worn:
		st.entering_host = int(host)
		st.zones.move((worn[host] as GameObject).object_id, BF, pid)
		st.entering_host = 0


static func _ith(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, seat: int, key: String) -> void:
	var st := engine.state
	if seat < 0:
		return
	if not entry.ctx.has(key):
		var hand := _in(engine, HAND, seat)
		if hand.is_empty():
			return
		var at: GameObject = hand[st.rng.randi_range(0, hand.size() - 1)]
		entry.ctx[key] = at.object_id
		_tell(engine, seat, "%s reveals %s." % [st.players[seat].name, ex._name_of(engine, at.object_id)])
	var card: GameObject = st.objects.get(int(entry.ctx[key]))
	if card == null or card.zone != HAND:
		return
	var price := 1 if (card.definition as CardDefinition).is_land() else RulesEngine.mana_value(card)
	var pays := price == 0
	if price > 0 and st.players[seat].life >= price:
		var ans := ex._ask_yes_no(engine, entry, seat, key + "_pay", "Pay %d life to keep %s? Otherwise you discard it." % [price, ex._name_of(engine, card.object_id)], [card.object_id])
		if ans.s == "paused":
			return
		pays = bool(ans.value) if ans.s == "picked" else price <= 3 and st.players[seat].life > 12
	if pays:
		engine.pay_life(seat, price)
	else:
		engine.discard_card(seat, card.object_id)


static func _flips(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String) -> void:
	var pid := entry.controller_id
	var most := int(p["most"])
	var ans := ex._ask(engine, entry, pid, key, "How many coins do you flip? A card for each you win, %d damage for each you lose." % int(p["hurt"]),
		range(1, most + 1).map(func(n: int) -> Dictionary: return {"value": n, "label": "%d coin%s" % [n, "" if n == 1 else "s"], "detail": ""}), false)
	if ans.s == "paused":
		return
	var n := int(ans.value) if ans.s == "picked" else clampi((engine.state.players[pid].life - 5) / int(p["hurt"]) / 2, 1, most)
	var sure := engine.coins_are_won(pid)
	var won := 0
	for _i in n:
		won += 1 if engine.flip_coin(pid, sure) else 0
	_tell(engine, pid, "%s flips %d coin%s and wins %d." % [engine.state.players[pid].name, n, "" if n == 1 else "s", won])
	var after: Array = [{"kind": "DRAW", "params": {"n": won}}] if won > 0 else []
	for _i in n - won:
		after.append({"kind": "DEAL_DAMAGE", "params": {"n": int(p["hurt"]), "who": "CONTROLLER"}})
	if won >= 5:
		after.append({"kind": "ZONE_PLAY", "params": {"spec": {"zone": "HAND", "free": true, "spells": [{}]}, "who": "CONTROLLER"}})
	_then(entry, after)


static func _double_or_nothing(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, them: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if them < 0:
		return
	var run: Dictionary = entry.ctx.get_or_add(key, {"stake": 1, "n": 0, "by": -1})
	while int(run["stake"]) < 1000000000:
		var by := int(run["by"])
		var stake := int(run["stake"])
		if by >= 0:
			var ans := ex._ask_yes_no(engine, entry, by, "%s_%d" % [key, int(run["n"])], "You won the flip. Flip again, for %d life this time?" % stake)
			if ans.s == "paused":
				return
			## (a bot stops when the next loss could cost it the game, or once the other player is beaten)
			if not (bool(ans.value) if ans.s == "picked" else st.players[by].life > stake * 2 and st.players[pid + them - by].life > 0):
				return
		var won := engine.flip_coin(pid, engine.coins_are_won(pid))
		var winner := pid if won else them
		_do(ex, engine, entry, source, "GAIN_LIFE", {"n": stake, "who": "PID_%d" % winner})
		_do(ex, engine, entry, source, "LOSE_LIFE", {"n": stake, "who": "PID_%d" % (them if won else pid)})
		run["by"] = winner
		run["stake"] = stake * 2
		run["n"] = int(run["n"]) + 1


static func _dilemma(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, n: Array, key: String) -> void:
	var st := engine.state
	var foes := _seats(engine, entry.controller_id).filter(func(i: int) -> bool: return i != entry.controller_id)
	var silent: Array = []
	for foe in foes:
		var ans := ex._ask(engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Silence or snitch? Everybody silent: %d damage each. Everybody snitches: %d damage each. Otherwise %d damage to each who was silent." % n,
			[{"value": 1, "label": "Silence", "detail": ""}, {"value": 2, "label": "Snitch", "detail": ""}], false)
		if ans.s == "paused":
			return
		## (alone, silence costs less; with others around nobody can be trusted)
		if (int(ans.value) if ans.s == "picked" else (1 if foes.size() == 1 else 2)) == 1:
			silent.append(foe)
	for foe in foes:
		_tell(engine, int(foe), "%s chose %s." % [st.players[int(foe)].name, "silence" if silent.has(foe) else "snitch"])
	var hit: Array = foes if silent.is_empty() else silent
	for foe in hit:
		_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": int(n[1] if silent.is_empty() else n[0] if silent.size() == foes.size() else n[2]), "who": "PID_%d" % int(foe)})


static func _feathered(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, cost: String, key: String) -> void:
	var pid := entry.controller_id
	var spell: StackEntry = AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
	if spell == null:
		return
	var fits := _bf(engine).filter(func(o: GameObject) -> bool: return o != source and engine.is_creature_now(o) and AbilityExecutor.StackEffects.could_target(engine, spell, o.object_id))
	var mine := _by_worth(engine, fits.filter(func(o: GameObject) -> bool: return o.controller_id == pid), true)
	if engine.interactive_seats.has(pid):
		mine += fits.filter(func(o: GameObject) -> bool: return o.controller_id != pid)
	var price := func(n: int) -> ManaCost: return ManaCost.parse(cost.repeat(n))
	var most := 0
	while most < mine.size() and engine.can_afford(pid, price.call(most + 1)):
		most += 1
	var got: Variant = _pick_many(ex, engine, entry, pid, key, "Pay %s for each creature to get a copy of %s aimed at it?" % [cost, ex._name_of(engine, spell.object_id)], mine, most)
	if got == null or (got as Array).is_empty() or not engine.pay_now(pid, price.call((got as Array).size())):
		return
	for o in got:
		AbilityExecutor.StackEffects.copy_entry(engine, spell, pid, true, {}, (o as GameObject).object_id)


static func _ambassador(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, them: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if them < 0:
		return
	var deck: Array = AbilityExecutor.SearchEffects.open(engine, pid, them)
	var list := _in(engine, LIB, them).filter(func(o: GameObject) -> bool: return deck.has(o.object_id))
	var bodies := _by_worth(engine, list.filter(func(o: GameObject) -> bool: return _is_kind(o, "creature")), true)
	var found: Variant = _pick(ex, engine, entry, pid, key + "_find", "Search %s's library for a card. If it's a creature card they don't name, you may put it onto the battlefield." % st.players[them].name,
		bodies + list.filter(func(o: GameObject) -> bool: return not bodies.has(o)), true, bodies[mini(st.turn_number % 3, bodies.size() - 1)] if not bodies.is_empty() else null)
	if found is String:
		return
	var name: Variant = AbilityExecutor.NameEffects.ask(ex, engine, entry, them, key + "_name", ex._name_of(engine, entry.source_id), {}, "OWN_LIBRARY")
	if name == null:
		return
	if not entry.ctx.has(key):
		entry.ctx[key] = true
		_tell(engine, them, "%s names %s." % [st.players[them].name, str(name)])
	if found != null and _is_kind(found, "creature") and not _like(found, null, {"name": str(name).to_lower()}):
		var ans := ex._ask_yes_no(engine, entry, pid, key + "_take", "They named %s. Put %s onto the battlefield under your control?" % [str(name), ex._name_of(engine, (found as GameObject).object_id)], [(found as GameObject).object_id])
		if ans.s == "paused":
			return
		if ans.s == "auto" or bool(ans.value):
			st.zones.move((found as GameObject).object_id, BF, pid)
	engine.searched(pid, them)
	engine.shuffle_library(them)


static func _sanity(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, seat: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if seat < 0:
		return
	if not entry.ctx.has(key):
		entry.ctx[key] = {"n": 0, "theirs": [], "yours": []}
		_tell(engine, seat, "%s's hand: %s." % [st.players[seat].name, _named(ex, engine, _in(engine, HAND, seat))])
	var run: Dictionary = entry.ctx[key]
	while not _in(engine, HAND, seat).is_empty():
		var n := int(run["n"])
		var keeps := n % 2 == 0
		var card: Variant = _pick(ex, engine, entry, seat if keeps else pid, "%s_%d" % [key, n], "Exile a card you'll get back." if keeps else "Exile a card that goes to their graveyard.", _by_worth(engine, _in(engine, HAND, seat), true), false)
		if card is String or card == null:
			return
		var gone: GameObject = st.zones.move((card as GameObject).object_id, EX, seat)
		run["n"] = n + 1
		if gone != null:
			(run["theirs" if keeps else "yours"] as Array).append(gone.object_id)
	for side in ["theirs", "yours"]:
		for id in run[side]:
			if st.objects.has(int(id)) and (st.objects[int(id)] as GameObject).zone == EX:
				st.zones.move(int(id), HAND if side == "theirs" else GY, seat)


static func _spotlight(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var stars: Array = []
	var rich := 0
	for foe in _seats(engine, pid):
		if int(foe) == pid:
			continue
		var own := _by_worth(engine, _creatures(engine, int(foe)), true)
		var ans := ex._ask(engine, entry, int(foe), "%s_%d" % [key, int(foe)], "Fame: %s gets one of your creatures until end of turn. Fortune: they draw a card and create a Treasure." % st.players[pid].name,
			[{"value": 1, "label": "Fame", "detail": ""}, {"value": 2, "label": "Fortune", "detail": ""}], false)
		if ans.s == "paused":
			return
		if (int(ans.value) if ans.s == "picked" else (1 if own.is_empty() or engine.power_of(own[0]) <= 2 else 2)) == 2:
			rich += 1
			continue
		var star: Variant = _pick(ex, engine, entry, pid, "%s_%d_star" % [key, int(foe)], "Which of %s's creatures do you take until end of turn?" % st.players[int(foe)].name, own, false)
		if star is String:
			return
		if star != null:
			stars.append(star)
	if not stars.is_empty():
		_do(ex, engine, entry, source, "GAIN_CONTROL", {"each": {"ids": _ids(stars)}, "duration": "END_OF_TURN"})
		for o in stars:
			engine.untap(o)
		_do(ex, engine, entry, source, "PUMP", {"each": {"ids": _ids(stars)}, "power": 0, "toughness": 0, "keywords": ["Haste"], "duration": "END_OF_TURN"})
	var after: Array = []
	for _i in rich:
		after.append({"kind": "DRAW", "params": {"n": 1}})
		after.append({"kind": "CREATE_TOKEN", "params": {"token": "treasure", "count": 1}})
	_then(entry, after)


static func _assimilate(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if bool(p.get("home", false)):
		for o in _bf(engine).filter(func(c: GameObject) -> bool: return int(c.marks.get("assimilated_by", 0)) == entry.source_id):
			var away: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
			if away != null and away.zone == EX:
				st.zones.move(away.object_id, BF, away.owner_id)
		return
	var it: GameObject = null
	if p.has("tops"):
		var shown: Array = []
		var found: Array = []
		for seat in ex._players_for(engine, entry, str(p["tops"])):
			for o in _in(engine, LIB, int(seat)):
				shown.append(o)
				if _is_kind(o, "creature"):
					found.append(o)
					break
		if not entry.ctx.has(key):
			entry.ctx[key] = true
			_tell(engine, pid, "Revealed: %s." % _named(ex, engine, shown))
		var best: Variant = _pick(ex, engine, entry, pid, key, "Assimilate which creature card?", _by_worth(engine, found, true), false)
		if best is String:
			return
		it = best
		for seat in ex._players_for(engine, entry, str(p["tops"])):
			_bottom(engine, int(seat), shown.filter(func(o: GameObject) -> bool: return o != it and o.owner_id == int(seat)), true)
	elif p.has("target"):
		it = _target(engine, entry, p)
	else:
		var lot := AbilityExecutor.PlayEffects._cards(ex, engine, entry, str(p["cards"])).filter(func(o: GameObject) -> bool: return _is_kind(o, "creature"))
		var one: Variant = _pick(ex, engine, entry, pid, key, "Assimilate which creature card?", _by_worth(engine, lot, true), false)
		if one is String:
			return
		it = one
	if it == null:
		return
	if it.zone == BF:
		_do(ex, engine, entry, source, "GAIN_CONTROL", {"each": {"ids": [it.object_id]}})
	elif it.zone in [GY, EX, LIB]:
		it = st.zones.move(it.object_id, BF, pid)
	if it == null or it.zone != BF:
		return
	entry.ctx["last_moved"] = it.object_id
	it.marks["assimilated_by"] = entry.source_id
	engine.add_counters(it, "+1/+1", 1, pid)
	_do(ex, engine, entry, source, "PUMP", {"each": {"ids": [it.object_id]}, "power": 0, "toughness": 0, "keywords": [], "duration": "PERMANENT",
		"change": {"card_add": ["Artifact", "Creature"], "creature_set": ["Borg"]}})


# --- Conditions and amounts ---------------------------------------------------------------------------------------------------------------------

static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## "if it's the first instant spell, the first sorcery spell, or the first Otter spell other than ~ you've cast this turn"
	if how.has("first_of"):
		var spell: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		if spell == null or source == null:
			return false
		var others: Array = (engine.state.players[spell.controller_id] as PlayerState).spells_cast.filter(func(o: GameObject) -> bool:
			return o != spell and o != source and o.object_id != source.linked_from)
		return (how["first_of"] as Array).any(func(q: Dictionary) -> bool:
			return Query._matches(spell, source, q) and not others.any(func(o: GameObject) -> bool: return Query._matches(o, source, q)))
	## "Whenever ~ and another creature attack different players"
	if how.has("apart_attack"):
		var cs := engine.state.combat as CombatState
		if cs == null or source == null or not cs.attacker_ids.has(source.object_id) or RulesEngine.AttackTargets.thing(engine, source.object_id) != null:
			return false
		for id in cs.attacker_ids:
			if id != source.object_id and RulesEngine.AttackTargets.thing(engine, id) == null and int(cs.defenders.get(id, -1)) != int(cs.defenders.get(source.object_id, -1)):
				return true
		return false
	## "Whenever a noncreature artifact is sacrificed or destroyed"
	if how.has("wrecked"):
		return bool(ctx.get("destroyed", false)) or (ctx.get("was") is GameObject and bool((ctx["was"] as GameObject).marks.get("sacrificed", false)))
	return AbilityExecutor.DipperEffects.MerlinEffects.lets(engine, source, how, ctx)


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	match str(d.get("expr", "")):
		"IF_SMALL":
			var one: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			return int(d["n"]) if one != null and RulesEngine.mana_value(one) <= int(d["mv"]) else 0
		"HOLDERS":
			var who := {}
			for id in entry.ctx.get("moved_ids", []):
				var o: GameObject = st.objects.get(int(id))
				if o != null and o.zone == BF and o.controller_id != entry.controller_id:
					who[o.controller_id] = true
			return who.size()
		"BURNED":
			## ("spend only black and/or red mana on X": as much of the black as fits is for X, the {B} of the cost apart)
			var black := int((source.marks.get("spent_amounts", {}) as Dictionary).get("B", 0)) if source != null else 0
			return mini(ex._value(engine, entry, source, {"expr": "CAPPED"}), clampi(black - 1, 0, ex._value(engine, entry, source, {"expr": "X"})))
		"NAMED_IN_HAND":
			var seat := _seat(entry, d)
			var said := str(entry.ctx.get("named", "")).to_lower()
			return int(d["per"]) * _in(engine, HAND, seat).filter(func(c: GameObject) -> bool: return said != "" and _like(c, source, {"name": said})).size() if seat >= 0 else 0
		"LANDS_BEHIND":
			var lands := func(i: int) -> int: return _of(engine, i).filter(func(o: GameObject) -> bool: return _is_kind(o, "land")).size()
			return maxi(0, _seats(engine, entry.controller_id).map(lands).max() - int(lands.call(entry.controller_id)))
		"KINDS_LEFT":
			var kinds := {}
			for o in _of(engine, entry.controller_id) + _in(engine, GY, entry.controller_id):
				for k in _types_now(o):
					kinds[k] = true
			return kinds.size()
		"PRIME":
			var number := ex._value(engine, entry, source, d["of"])
			if number < 2:
				return 0
			for i in range(2, number):
				if number % i == 0:
					return 0
			return 1
		"SNOWED":
			## (Snowblind; its toughness without this: LayerManager._counted_bonus answers 0 while it's being worked out)
			var host: GameObject = st.objects.get(source.attached_to) if source != null else null
			if host == null:
				return 0
			var fights := st.combat is CombatState and (st.combat as CombatState).attacker_ids.has(host.object_id)
			var side := engine.defender_of(host.object_id) if fights else host.controller_id
			var white := _of(engine, side).filter(func(o: GameObject) -> bool: return Query._matches(o, source, {"type": "land", "snow": true})).size() if side >= 0 else 0
			return -(mini(white, maxi(0, engine.toughness_of(host) - int(d["spare"]))) if d.has("spare") else white)
	return LinnetEffects.value(ex, engine, entry, source, d)
