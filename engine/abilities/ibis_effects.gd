extends "res://engine/abilities/doing.gd"
## What IbisWords and IbisLines (engine/cards/ibis_words.gd, ibis_lines.gd) write:
##   HIGHEST_WINS   {}: whoever has the most life wins; a tie for it is a draw
##   EQUIPOISE      {target}: as many lands (then artifacts, then creatures) as that player has more than you phase out, your choice
##   VARIED         {types}: any number of cards from your graveyard with that many card types are exiled, a permanent card of them comes back
##   TOPS_TRADE     {with, first}: two players reveal their top card, lose the other card's mana value in life, and take their own
##   TRIAD          {}: of the cards just exiled you may play your own and the cheaper ones for free
##   LAIR           {}: the player whose step it is exiles a random card from their hand, to play this turn or lose it
##   LAPSE          {id}: that card, still in exile, goes to its owner's graveyard
##   FRAY           {name}: ~ and every creature without such a counter are exiled, the counters go
##   WEAVE          {}: a creature card each opponent milled this turn comes to you
##   BUZZ           {query}: up to one such permanent of each player is destroyed; their controllers may search for a basic land
##   TAP_TO_TAKE    {}: for each opponent you may tap a creature, to take one of theirs with no more power
##   SLOW           {who}: that player's speed drops by 1 if it's the greatest, never below 1
##   LEVEL_LANDS    {}: everybody with fewer lands than the player with the most searches for the difference in basics
##   HOMEWARD       {}: the spell it's about is exiled instead of going to the graveyard, and returns to hand at the next end step
##   SWINDLE        {}: your top card is revealed; if it shares a type with the spell, that's countered and its player may cast the card
##   CITY           {}: a card exiled with ~ named like the one played goes to its owner's hand; none left: ~ for an extra turn
##   SAFE           {target, link}: you and that player each secretly choose 1, 2, or 3; the link: whether they match
##   STRIP_AURAS    {slots}: all Auras on the permanents in those slots are destroyed
##   SWAP_BLOCKS    {a, b}: two blockers trade what they block, if both could
##   SHAPE          {rules}: ~ becomes a copy of a creature you choose until it's turned face down, with those rules as well
##   DOPPEL_BACK    {}: what was put onto the battlefield is sacrificed, and ~ comes back from exile if it was
##   WILD_HUNT      {target, kind}: all your untapped creatures of that kind tap and hit the target, which hits back among them
##   OUTER_BITE     {by, to}: the creature in that slot of the ability before hits the one in this ability's slot with its power
##   RITE           {}: everybody sacrifices one, two, then three artifacts, creatures and lands, in the order you choose
##   POX            {}: everybody loses a third of their life, hand, creatures and lands
##   OVER_TOP       {}: everybody puts the permanent cards from their top cards onto the battlefield, one for each nonland permanent
##   SPLIT_LANDS    {}: everybody's nontoken lands are split into two piles; an opponent picks the one that's destroyed, the other is tapped
##   PARLEY         {}: an opponent splits the cards just exiled into two piles; one comes to you, the other goes to the graveyards
##   INSIGHTS       {}: each opponent picks a different nonland card of those shown for your hand
##   RALLY          {n, spec}: that many cards are exiled until the last one is a land; a token for each nonland card
##   BID            {start, then, against, only_you}: players bid life; the winner loses it, and `then` happens with WINNER as who
##   FOE_SORTS      {n, picked, rest, cards, tapped, all_if}: an opponent picks n of the cards; where those and the others go
##   MINDBLAZE      {target, n}: a number is chosen; n damage if the target's library has just as many cards of the chosen name
##   AUGURY         {}: a land from among the exiled cards, and one free spell of each nonland card type of them this turn
##   COMMANDERS_STRIKE {}: each commander creature you control hits what dealt the damage
##   ABOUT_FACE     {}: attackers leave combat and untap, to attack somebody else in another combat phase
##   CHANCE         {}: a source of yours; its next damage this turn is doubled or prevented, as the coin falls
##   HALVED         {target}: destroys it; its controller gets two copies of half its size if it died
##   SURE_HURT      {target}: damage to it can't be prevented or moved this turn
##   TETHER         {target, gone SELF/IT/LOST, act}: when ~ / it leaves the battlefield (you lose control of it) this turn, the other goes too
##   HOLD_FOES      {slots}: what those creatures blocked this turn is tapped and stays so during its controller's next untap step
##   OFF_EXILED     {name, link}: you may take such a counter off a card the player it happened to owns in exile
##   WARDED_FROM    {until}: you gain protection from the player it's about
##   KEEP_SEEN      {mv_max}: cards of at most that mana value just put into your graveyard go to your hand
##   FOR_ENERGY     {}: you may cast the card just exiled for its mana value in energy
## Amounts: BACK_TOUGHNESS, BACK_WITH_YOU (the card that just came back), EVENT_TOP_MV, COLOR_PAIRS, KW_FOUND {words}, ITS_COUNTERS.
## No class_name: preload it (HeronEffects.IbisEffects).

const KiteEffects := preload("res://engine/abilities/kite_effects.gd")

const KINDS := ["HIGHEST_WINS", "EQUIPOISE", "VARIED", "TOPS_TRADE", "TRIAD", "LAIR", "LAPSE", "FRAY", "WEAVE", "BUZZ", "TAP_TO_TAKE", "SLOW", "LEVEL_LANDS", "HOMEWARD", "SWINDLE", "CITY",
	"SAFE", "STRIP_AURAS", "SWAP_BLOCKS", "SHAPE", "DOPPEL_BACK", "WILD_HUNT", "OUTER_BITE", "RITE", "POX", "OVER_TOP", "SPLIT_LANDS", "PARLEY", "INSIGHTS", "RALLY", "BID", "FOE_SORTS",
	"MINDBLAZE", "AUGURY", "COMMANDERS_STRIKE", "ABOUT_FACE", "CHANCE", "HALVED", "SURE_HURT", "TETHER", "HOLD_FOES", "OFF_EXILED", "WARDED_FROM", "KEEP_SEEN", "FOR_ENERGY", "TURNED_UP"]
const LISTS := ["artifact", "creature", "land"]


static func handles(kind: String) -> bool:
	return kind in KINDS or KiteEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if KiteEffects.handles(str(fx.kind)):
		KiteEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var them := int(entry.ctx.get("player_id", -1))
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"HIGHEST_WINS":
			var alive := _seats(engine, pid)
			var top: int = alive.map(func(i: int) -> int: return st.players[i].life).max()
			var first: Array = alive.filter(func(i: int) -> bool: return st.players[i].life == top)
			if first.size() == 1:
				entry.controller_id = int(first[0])
				_do(ex, engine, entry, source, "WIN_GAME", {})
				entry.controller_id = pid
				return
			## (a draw isn't losing: nothing that keeps a player from losing helps, CR 104.4c)
			_tell(engine, pid, "The highest life total is tied: the game is a draw.")
			for i in alive:
				st.players[int(i)].lost = true
			engine.sba.check(engine)
		"EQUIPOISE":
			_equipoise(ex, engine, entry, source, _seat(entry, p), key)
		"VARIED":
			_varied(ex, engine, entry, source, int(p["types"]), key)
		"TOPS_TRADE":
			var two := [int(TargetingManager.decode_player(int(entry.targets[int(p["first"])]))) if p.has("first") else pid, int(TargetingManager.decode_player(int(entry.targets[int(p["with"])])))]
			two = two.filter(func(i: int) -> bool: return i >= 0 and not st.players[i].lost)
			var cards := {}
			for i in two:
				var deck := _in(engine, LIB, int(i))
				if not deck.is_empty():
					cards[i] = deck[0]
					_tell(engine, int(i), "%s reveals %s." % [st.players[int(i)].name, ex._name_of(engine, (deck[0] as GameObject).object_id)])
			if two.size() == 2:
				for i in 2:
					var other: Variant = cards.get(two[1 - i])
					var much := RulesEngine.mana_value(other) if other is GameObject else 0
					if much > 0:
						_do(ex, engine, entry, source, "LOSE_LIFE", {"n": much, "who": "PID_%d" % int(two[i])})
			for i in cards:
				st.zones.move((cards[i] as GameObject).object_id, HAND, int(i))
		"TRIAD":
			var lot: Array = _exiled(engine, entry)
			var own: Array = lot.filter(func(o: GameObject) -> bool: return o.owner_id == pid)
			if own.is_empty():
				return
			var worth := RulesEngine.mana_value(own[0])
			for o in lot:
				if o == own[0] or RulesEngine.mana_value(o) < worth:
					_do(ex, engine, entry, source, "PERMIT", {"cards": "ID_%d" % (o as GameObject).object_id, "free": true, "until": "TURN"})
		"LAIR":
			if them < 0:
				return
			var from := st.next_object_id
			_do(ex, engine, entry, source, "EXILE_FROM", {"who": "TRIGGER_PLAYER", "zones": ["HAND"], "n": 1, "random": true})
			for id in _made_since(engine, from, EX):
				_do(ex, engine, entry, source, "PERMIT", {"cards": "ID_%d" % int(id), "who": "TRIGGER_PLAYER", "until": "TURN"})
				_do(ex, engine, entry, source, "LATER", {"step": "END", "whose": "ANY", "ability": _next_time([{"kind": "LAPSE", "params": {"id": int(id)}}])})
		"LAPSE":
			var late: GameObject = st.objects.get(int(p["id"]))
			if late != null and late.zone == EX:
				st.zones.move(late.object_id, GY, late.owner_id)
		"FRAY":
			var word := str(p["name"])
			var gone := _bf(engine).filter(func(o: GameObject) -> bool: return (engine.is_creature_now(o) and int(o.counters.get(word, 0)) <= 0) or (source != null and o.object_id == source.object_id))
			for o in gone:
				st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
			for o in _bf(engine):
				if engine.is_creature_now(o):
					(o as GameObject).counters.erase(word)
		"WEAVE":
			var woven: Array = []
			for foe in _seats(engine, pid):
				if int(foe) == pid:
					continue
				var fresh := _in(engine, GY, int(foe)).filter(func(o: GameObject) -> bool: return _like(o, source, {"type": "creature", "put_there": "LIBRARY"}))
				fresh.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
				var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(foe)], "Put which creature card %s milled this turn onto the battlefield under your control?" % st.players[int(foe)].name, fresh, false)
				if one is String:
					return
				if one != null:
					woven.append(one)
			if not woven.is_empty():
				_do(ex, engine, entry, source, "RETURN_ALL_GY", {"everyones": true, "query": {"ids": _ids(woven)}})
		"BUZZ":
			_buzz(ex, engine, entry, source, p, key)
		"TAP_TO_TAKE":
			_tap_to_take(ex, engine, entry, source, key)
		"SLOW":
			for who in ex._players_for(engine, entry, str(p["who"])):
				var fast: int = st.players[int(who)].speed
				if fast > 1 and _seats(engine, pid).all(func(i: int) -> bool: return i == int(who) or st.players[i].speed < fast):
					st.players[int(who)].speed = fast - 1
					_tell(engine, int(who), "%s's speed drops to %d." % [st.players[int(who)].name, fast - 1])
		"LEVEL_LANDS":
			var lands := {}
			for i in _seats(engine, st.active_player_id):
				lands[i] = _of(engine, int(i)).filter(func(o: GameObject) -> bool: return engine._is_land(o)).size()
			var most: int = lands.values().max()
			var finds: Array = []
			for i in lands:
				if int(lands[i]) < most:
					finds.append({"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": most - int(lands[i]), "tapped": true, "to": "BATTLEFIELD", "for": "PID_%d" % int(i)}})
			_then(entry, finds)
		"HOMEWARD":
			var spell := AbilityExecutor.StackEffects.entry_of(engine, entry, "TRIGGER")
			if spell != null:
				spell.ctx["homeward"] = {"pid": pid, "source": entry.source_id}
		"SWINDLE":
			_swindle(ex, engine, entry, source, them, key)
		"CITY":
			_city(ex, engine, entry, source, key)
		"SAFE":
			var says: Array = []
			for who in [pid, _seat(entry, p)]:
				if int(who) < 0:
					return
				var part := "%s_%d" % [key, int(who)]
				if not entry.ctx.has(part):
					entry.ctx[part] = st.rng.randi_range(1, 3)
				var ans := ex._ask(engine, entry, int(who), part, "Secretly choose a number.", [1, 2, 3].map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""}), false)
				if ans.s == "paused":
					return
				says.append(int(ans.value) if ans.s == "picked" else int(entry.ctx[part]))
			_tell(engine, pid, "The choices are revealed: %d and %d." % [int(says[0]), int(says[1])])
			entry.choices[str(p["link"])] = says[0] == says[1]
		"STRIP_AURAS":
			var hosts: Array = (p["slots"] as Array).map(func(i: Variant) -> int: return int(entry.targets[int(i)]) if int(i) < entry.targets.size() else 0)
			var worn := _bf(engine).filter(func(o: GameObject) -> bool: return hosts.has(o.attached_to) and engine.layers.has_subtype(st, o, "Aura"))
			if not worn.is_empty():
				_do(ex, engine, entry, source, "DESTROY_ALL", {"query": {"ids": _ids(worn)}})
		"SWAP_BLOCKS":
			_swap_blocks(engine, _target(engine, entry, p, "a"), _target(engine, entry, p, "b"))
		"SHAPE":
			if source == null or source.zone != BF:
				return
			var models := _bf(engine).filter(func(o: GameObject) -> bool: return o != source and engine.is_creature_now(o))
			models.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
			var model: Variant = _pick(ex, engine, entry, pid, key, "Become a copy of which creature?", models, true)
			if model is GameObject:
				take_shape(source, model, p["rules"])
				_tell(engine, pid, "%s becomes a copy of %s." % [(source.printed_def as CardDefinition).name, ex._name_of(engine, (model as GameObject).object_id)])
		"TURNED_UP":
			if source != null:
				engine.kw.turned_up(source, int(entry.ctx.get("doer", pid)))
		"DOPPEL_BACK":
			var guest: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
			if guest == null or guest.zone != BF or guest.controller_id != pid or not engine.can_be_sacrificed(guest):
				return
			st.zones.sacrifice(guest.object_id)
			var me: GameObject = st.objects.get(int(entry.ctx.get("self_now", 0)))
			if st.objects.get(guest.object_id) == guest and guest.zone == BF:
				return
			if me != null and me.zone == EX:
				st.zones.move(me.object_id, BF, pid)
		"WILD_HUNT":
			_wild_hunt(ex, engine, entry, p, key)
		"OUTER_BITE":
			var slots: Array = entry.ctx.get("outer_targets", [])
			var biter: GameObject = st.objects.get(int(slots[int(p["by"])])) if int(p["by"]) < slots.size() else null
			var bitten := _target(engine, entry, p, "to")
			if biter != null and biter.zone == BF and bitten != null:
				engine.damage_object(biter, bitten, maxi(0, engine.power_of(biter)))
		"RITE":
			_rite(ex, engine, entry, key)
		"POX":
			_pox(ex, engine, entry, source, key)
		"OVER_TOP":
			var shown := {}
			for i in _seats(engine, st.active_player_id):
				var deep := _of(engine, int(i)).filter(func(o: GameObject) -> bool: return not engine._is_land(o)).size()
				shown[i] = _in(engine, LIB, int(i)).slice(0, deep)
				if not (shown[i] as Array).is_empty():
					_tell(engine, int(i), "%s reveals %s." % [st.players[int(i)].name, _named(ex, engine, shown[i])])
			for lasting in [true, false]:
				for i in shown:
					for o in shown[i]:
						if (o as GameObject).definition is CardDefinition and ((o as GameObject).definition as CardDefinition).is_permanent_type() == lasting:
							st.zones.move((o as GameObject).object_id, BF if lasting else GY, int(i))
		"SPLIT_LANDS":
			_split_lands(ex, engine, entry, key)
		"PARLEY":
			_parley(ex, engine, entry, key)
		"INSIGHTS":
			_insights(ex, engine, entry, key)
		"RALLY":
			var many := 0
			for _round in 999:
				var last: GameObject = null
				for _i in int(p["n"]):
					var off := _exile_tops(ex, engine, entry, source, "CONTROLLER", 1)
					if off.is_empty():
						continue
					last = off[0]
					many += 0 if (last.definition as CardDefinition).is_land() else 1
				if last == null or (last.definition as CardDefinition).is_land():
					break
			if many > 0:
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"spec": p["spec"], "count": many, "tapped": false})
		"BID":
			_bid(ex, engine, entry, source, p, key)
		"FOE_SORTS":
			_foe_sorts(ex, engine, entry, source, p, key)
		"MINDBLAZE":
			var seat := _seat(entry, p)
			var said := str(entry.ctx.get("named", ""))
			var counts: Array = range(1, 100).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""})
			var num := ex._ask(engine, entry, pid, key, "How many cards named %s are in that library?" % said, counts, false)
			if num.s == "paused" or seat < 0:
				return
			var deck := _in(engine, LIB, seat)
			_tell(engine, seat, "%s reveals their library." % st.players[seat].name)
			var hits := deck.filter(func(o: GameObject) -> bool: return said != "" and _like(o, source, {"name": said.to_lower()})).size()
			if hits == (int(num.value) if num.s == "picked" else 1):
				_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": int(p["n"]), "target": int(p["target"])})
			engine.shuffle_library(seat)
		"AUGURY":
			var pile := _exiled(engine, entry)
			var soil := pile.filter(func(o: GameObject) -> bool: return (o.definition as CardDefinition).is_land())
			var land: Variant = _pick(ex, engine, entry, pid, key, "Put a land card from among them onto the battlefield?", soil, true)
			if land is String:
				return
			if land != null:
				st.zones.move((land as GameObject).object_id, BF, pid)
			var rows: Array = st.players[pid].zone_plays
			rows.append({"n": 1 + int(rows.map(func(r: Dictionary) -> int: return int(r["n"])).max() if not rows.is_empty() else 0), "source": entry.source_id, "used": {}, "turn": st.turn_number,
				"ids": _ids(pile.filter(func(o: GameObject) -> bool: return not (o.definition as CardDefinition).is_land())),
				"spec": {"zone": "MY_EXILE", "spells": [{}], "free": true, "each_kind": true, "spell_kinds": true}})
		"COMMANDERS_STRIKE":
			var dealer: GameObject = st.objects.get(int(entry.ctx.get("damage_source", 0)))
			if dealer == null or dealer.zone != BF:
				return
			for o in _creatures(engine, pid):
				if (o as GameObject).is_commander:
					engine.damage_object(o, dealer, maxi(0, engine.power_of(o)))
		"ABOUT_FACE":
			_about_face(ex, engine, entry, source)
		"CHANCE":
			_chance(ex, engine, entry, key)
		"HALVED":
			var whole := _target(engine, entry, p)
			if whole == null or whole.zone != BF:
				return
			var size := [engine.power_of(whole), engine.toughness_of(whole)]
			var host_seat := whole.controller_id
			var seen := st.log.seq()
			_do(ex, engine, entry, source, "DESTROY", {"target": int(p["target"])})
			var died := func(e: GameEvent) -> bool:
				return e.type == EngineEnums.EventType.ZONE_CHANGE and int(e.payload.get("from_id", 0)) == whole.object_id and int(e.payload.get("to_zone", -1)) == GY
			if st.log.since(seen).any(died):
				_do(ex, engine, entry, source, "CREATE_TOKEN", {"copy_of": "TARGET_%d" % int(p["target"]), "count": 2, "tapped": false, "for": "PID_%d" % host_seat,
					"except": {"base_pt": size.map(func(n: int) -> int: return ceili(n / 2.0)), "add_types": [], "add_subtypes": [], "add_keywords": []}})
		"SURE_HURT":
			var frail := _target(engine, entry, p)
			if frail != null and frail.zone == BF:
				frail.marks["sure_hurt"] = st.turn_number
		"TETHER":
			var tied := _target(engine, entry, p)
			if tied == null or tied.zone != BF:
				return
			var how := str(p["gone"])
			var watched: int = {"SELF": entry.source_id, "IT": tied.object_id, "LOST": entry.source_id}[how]
			st.when_over.append({"lasts": {"k": "HELD" if how == "LOST" else "GONE", "pid": pid, "src": watched, "this_turn": true, "casts": 0, "turn": st.turn_number, "name": "", "late": false},
				"oid": entry.source_id if how == "IT" else tied.object_id, "act": str(p.get("act", "SACRIFICE")), "pid": pid, "src": entry.source_id})
		"HOLD_FOES":
			var guards: Array = (p["slots"] as Array).map(func(i: Variant) -> int: return int(entry.targets[int(i)]) if int(i) < entry.targets.size() else 0)
			var held := {}
			for row in st.blocks_this_turn:
				var foe_of: GameObject = row["attacker"]
				if guards.has((row["blocker"] as GameObject).object_id) and foe_of.zone == BF and st.objects.get(foe_of.object_id) == foe_of:
					held[foe_of.object_id] = true
			if not held.is_empty():
				_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": held.keys()}})
				_do(ex, engine, entry, source, "FREEZE", {"each": {"ids": held.keys()}})
		"OFF_EXILED":
			var marked := (_in(engine, EX, them) if them >= 0 else []).filter(func(o: GameObject) -> bool: return int(o.counters.get(str(p["name"]), 0)) > 0)
			var off_one: Variant = _pick(ex, engine, entry, pid, key, "Remove a %s counter from which card?" % str(p["name"]), marked, true)
			if off_one is String:
				return
			entry.choices[str(p["link"])] = off_one != null
			if off_one != null:
				KeywordEffects._counters(off_one, str(p["name"]), -1)
		"WARDED_FROM":
			if them >= 0 and them != pid:
				_do(ex, engine, entry, source, "PLAYER_GAINS", {"what": ["protection from player %d" % them], "who": "CONTROLLER", "until": str(p["until"])})
		"KEEP_SEEN":
			var cap := ex._value(engine, entry, source, p["mv_max"])
			for id in (entry.ctx.get("moved_ids", []) as Array).duplicate():
				var card: GameObject = st.objects.get(int(id))
				if card != null and card.zone == GY and card.owner_id == pid and RulesEngine.mana_value(card) <= cap:
					st.zones.move(card.object_id, HAND, pid)
		"FOR_ENERGY":
			for it in _exiled(engine, entry).slice(-1):
				var price := RulesEngine.mana_value(it)
				if st.players[pid].energy < price or (it as GameObject).zone != EX:
					return
				var sure := ex._ask_yes_no(engine, entry, pid, key, "Pay %d {E} to cast %s?" % [price, ex._name_of(engine, (it as GameObject).object_id)], [(it as GameObject).object_id])
				if sure.s == "paused" or (sure.s == "picked" and not bool(sure.value)):
					return
				entry.ctx["picked_ids"] = [(it as GameObject).object_id]
				_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "PICKED", "n": 1, "must": true})
				## (paid as it's cast: nothing is spent on one that couldn't be)
				if not engine.asking() and _in(engine, EX, (it as GameObject).owner_id).all(func(o: GameObject) -> bool: return o.object_id != int(entry.ctx["picked_ids"][0])):
					st.players[pid].spend_energy(price)


# --- What several of them need ----------------------------------------------------------------------------------------------------------------

## Which of two piles: 0 or 1, -1 while the question is open. `auto`: what a bot takes.
static func _which_pile(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, piles: Array, auto: int) -> int:
	var ans := ex._ask(engine, entry, pid, link, prompt, range(2).map(func(i: int) -> Dictionary:
		return {"value": i, "label": "%s pile (%d)" % [["First", "Second"][i], (piles[i] as Array).size()], "detail": _named(ex, engine, piles[i])}), false)
	if ans.s == "paused":
		return -1
	return int(ans.value) if ans.s == "picked" else auto


static func _total(engine: RulesEngine, list: Array) -> int:
	return list.reduce(func(sum: int, o: GameObject) -> int: return sum + _worth(engine, o), 0)


static func _is(engine: RulesEngine, o: GameObject, kind: String) -> bool:
	match kind:
		"creature":
			return engine.is_creature_now(o)
		"land":
			return engine._is_land(o)
	return _like(o, o, {"type": kind})


## ~ is a copy of that creature from now on, with those rules as well, until it's turned face down (SpareEffects.turn_down).
static func take_shape(me: GameObject, model: GameObject, rules: Array) -> void:
	var own: CardDefinition = me.printed_def if me.printed_def != null else me.definition
	var copy := ZoneManager.Rooms.copiable(model.definition as CardDefinition).copy_def()
	ZoneManager.apply_copy_exceptions(copy, {"add_types": [], "add_subtypes": [], "add_keywords": [], "rules": rules})
	me.printed_def = own
	me.definition = copy
	me.marks["until_down"] = true


# --- One by one -------------------------------------------------------------------------------------------------------------------------------

static func _equipoise(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, seat: int, key: String) -> void:
	var pid := entry.controller_id
	if seat < 0 or seat == pid:
		return
	for i in 3:
		var kind: String = ["land", "artifact", "creature"][i]
		if int(entry.ctx.get(key, 0)) > i:
			continue
		var theirs := _of(engine, seat).filter(func(o: GameObject) -> bool: return _is(engine, o, kind))
		var over := theirs.size() - _of(engine, pid).filter(func(o: GameObject) -> bool: return _is(engine, o, kind)).size()
		if over > 0:
			var got: Variant = _pick_many(ex, engine, entry, pid, "%s_%s" % [key, kind], "Choose %d %s%s %s controls to phase out" % [over, kind, "" if over == 1 else "s", engine.state.players[seat].name],
				_by_worth(engine, theirs, true), over, true)
			if got == null:
				return
			_do(ex, engine, entry, source, "PHASE_OUT", {"each": {"ids": _ids(got)}})
		entry.ctx[key] = i + 1


static func _kinds_among(list: Array) -> Array:
	var out: Array = []
	for o in list:
		for k in AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.kinds_of(o):
			if not out.has(k):
				out.append(k)
	return out


static func _varied(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, need: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var yard := _in(engine, GY, pid)
	if _kinds_among(yard).size() < need:
		return
	var lasting := func(o: GameObject) -> bool: return (o.definition as CardDefinition).is_permanent_type()
	var got: Array = []
	if engine.interactive_seats.has(pid):
		var many: Variant = _pick_many(ex, engine, entry, pid, key, "Exile cards with %d or more card types among them from your graveyard" % need, yard, yard.size())
		if many == null:
			return
		got = many
	else:
		## (the best permanent card, and no more others than it takes)
		for o in _by_worth(engine, yard.filter(lasting), true).slice(0, 1) + _by_worth(engine, yard, false):
			if _kinds_among(got).size() < need and not got.has(o) and _kinds_among(got + [o]).size() > _kinds_among(got).size():
				got.append(o)
	if got.is_empty():
		return
	if _kinds_among(got).size() < need:
		_tell(engine, pid, "Those cards don't have %d card types among them: nothing is exiled." % need)
		return
	var back: Variant = _pick(ex, engine, entry, pid, key + "_back", "Put which of them onto the battlefield with a finality counter?", _by_worth(engine, got.filter(lasting), true), false)
	if back is String:
		return
	var now := 0
	for o in got:
		var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, pid)
		if gone != null and o == back:
			now = gone.object_id
	if now > 0:
		_do(ex, engine, entry, source, "EXILED_REST", {"cards": "ID_%d" % now, "to": "BATTLEFIELD", "counters": {"finality": 1}})


static func _buzz(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var hit: Array = []
	for i in _seats(engine, pid):
		var open := _of(engine, int(i)).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"]))
		## (a bot leaves its own alone)
		if int(i) == pid and not engine.interactive_seats.has(pid):
			continue
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(i)], "Destroy a nonbasic land %s?" % ("you control" if int(i) == pid else st.players[int(i)].name + " controls"), _by_worth(engine, open, true), true)
		if one is String:
			return
		if one != null:
			hit.append(one)
	if hit.is_empty():
		return
	_do(ex, engine, entry, source, "DESTROY_ALL", {"query": {"ids": _ids(hit)}})
	_then(entry, hit.filter(func(o: GameObject) -> bool: return st.objects.get(o.object_id) != o or o.zone != BF).map(func(o: GameObject) -> Dictionary:
		return {"kind": "SEARCH_LIBRARY", "params": {"filter": {"basic_land": true}, "n": 1, "tapped": true, "to": "BATTLEFIELD", "for": "PID_%d" % o.controller_id}}))


static func _tap_to_take(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var pid := entry.controller_id
	var plan := {}
	for i in _seats(engine, pid):
		if int(i) == pid:
			continue
		var open := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return not o.tapped and not plan.values().has(o))
		open.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [key, int(i)], "Tap a creature to gain control of one %s controls with no more power?" % engine.state.players[int(i)].name, open, true)
		if one is String:
			return
		if one != null:
			plan[i] = one
	if plan.is_empty():
		return
	_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": _ids(plan.values())}})
	for i in plan:
		_do(ex, engine, entry, source, "REFLEXIVE", {"ability": {"kind": "TRIGGERED", "trigger": {"on": "REFLEXIVE"}, "costs": [], "restrictions": [],
			"targets": [{"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature", "controller_id": int(i), "power_max": engine.power_of(plan[i])}}],
			"effects": [{"kind": "GAIN_CONTROL", "params": {"target": 0, "duration": {"while": "CONTROL"}}}],
			"text": "Gain control of target creature that player controls with power %d or less for as long as you control ~." % engine.power_of(plan[i])}})


static func _swindle(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, them: int, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has(key):
		var deck := _in(engine, LIB, pid)
		if deck.is_empty() or them < 0:
			return
		var card: GameObject = deck[0]
		_tell(engine, pid, "%s reveals %s." % [st.players[pid].name, ex._name_of(engine, card.object_id)])
		var spell: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
		var shares := spell != null and _kinds_among([spell]).any(func(k: String) -> bool: return _kinds_among([card]).has(k))
		entry.ctx[key] = card.object_id if shares else 0
		if shares:
			_do(ex, engine, entry, source, "COUNTER_SPELL", {"trigger_spell": true})
	if int(entry.ctx[key]) == 0 or not st.objects.has(int(entry.ctx[key])):
		return
	entry.ctx["picked_ids"] = [int(entry.ctx[key])]
	_do(ex, engine, entry, source, "CAST_EXILED", {"cards": "PICKED", "who": "TRIGGER_PLAYER", "n": 1})


static func _city(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if source == null or source.zone != BF:
		return
	var played: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
	var with: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH")
	var same := with.filter(func(o: GameObject) -> bool: return played != null and _like(o, played, {"named_like": {"self": true}}))
	var one: Variant = _pick(ex, engine, entry, pid, key, "Put which exiled card into its owner's hand?", same, true)
	if one is String:
		return
	if one != null:
		st.zones.move((one as GameObject).object_id, HAND, (one as GameObject).owner_id)
		with.erase(one)
	if with.is_empty() and source.controller_id == pid and engine.can_be_sacrificed(source):
		st.zones.sacrifice(source.object_id)
		_do(ex, engine, entry, source, "EXTRA_TURN", {})


## Two blockers trade places (Sorrow's Path), when each could block everything the other one does.
static func _swap_blocks(engine: RulesEngine, one: GameObject, two: GameObject) -> void:
	var cs := engine.state.combat as CombatState
	if cs == null or one == null or two == null or one == two:
		return
	var held := func(o: GameObject) -> Array: return cs.blockers.keys().filter(func(a: Variant) -> bool: return (cs.blockers[a] as Array).has(o.object_id))
	var of_one: Array = held.call(one)
	var of_two: Array = held.call(two)
	if of_one.is_empty() or of_two.is_empty() or not of_two.all(func(a: Variant) -> bool: return engine.can_block_as(one.object_id, one.controller_id, int(a))) \
			or not of_one.all(func(a: Variant) -> bool: return engine.can_block_as(two.object_id, two.controller_id, int(a))):
		return
	for pair in [[one, of_one, of_two], [two, of_two, of_one]]:
		var it: GameObject = pair[0]
		for a in pair[1]:
			if not (pair[2] as Array).has(a):
				(cs.blockers[a] as Array).erase(it.object_id)
		for a in pair[2]:
			if (cs.blockers[a] as Array).has(it.object_id):
				continue
			(cs.blockers[a] as Array).append(it.object_id)
			var now: GameObject = engine.state.objects.get(int(a))
			engine.state.blocks_this_turn.append({"attacker": now, "blocker": it, "combat": cs.get_instance_id()})
			engine.state.log.append(EngineEnums.EventType.BLOCK, it.controller_id, {"blocker_id": it.object_id, "attacker_id": int(a)})


static func _wild_hunt(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String) -> void:
	var st := engine.state
	var prey := _target(engine, entry, p)
	if not entry.ctx.has(key):
		var pack := _creatures(engine, entry.controller_id).filter(func(o: GameObject) -> bool: return not o.tapped and engine.layers.has_subtype(st, o, str(p["kind"])))
		entry.ctx[key] = _ids(pack)
		_do(ex, engine, entry, null, "TAP_EACH", {"query": {"ids": _ids(pack)}})
		if prey != null and prey.zone == BF:
			for w in pack:
				engine.damage_object(w, prey, maxi(0, engine.power_of(w)))
	var hounds: Array = (entry.ctx[key] as Array).map(func(id: int) -> GameObject: return st.objects.get(id)).filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == BF)
	var bite := engine.power_of(prey) if prey != null and prey.zone == BF else 0
	if hounds.is_empty() or bite <= 0:
		return
	hounds = _by_worth(engine, hounds, true)
	## (a bot, or whoever just presses on: enough for the best ones first)
	var split := {}
	var left := bite
	for w in hounds:
		var take := mini(left, engine.damage_room(prey, w))
		if take > 0:
			split[(w as GameObject).object_id] = take
			left -= take
	if left > 0:
		var on: int = (hounds[0] as GameObject).object_id
		split[on] = int(split.get(on, 0)) + left
	var ans := ex._ask_distribution(engine, entry, prey.controller_id, key + "_back", "Divide %d damage from %s among the Wolves." % [bite, ex._name_of(engine, prey.object_id)], bite,
		hounds.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id).merged({"lethal": engine.damage_room(prey, o)})), hounds.size(), split)
	if ans.s == "paused":
		return
	var parts: Dictionary = ans.value if ans.s == "picked" else split
	for id in parts:
		engine.damage_object(prey, st.objects.get(int(id)), int(parts[id]))


## (Rite of Ruin: the first kind, then the second, then the third; each round is given up together)
static func _rite(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var order: Array = []
	for i in 2:
		var open := LISTS.filter(func(k: String) -> bool: return not order.has(k))
		## (a bot starts with what the others have more of)
		var ans := ex._ask(engine, entry, entry.controller_id, "%s_order_%d" % [key, i], "Which kind does each player sacrifice %s of?" % ["one", "two"][i],
			open.map(func(k: String) -> Dictionary: return {"value": LISTS.find(k), "label": k.capitalize() + "s", "detail": ""}), false)
		if ans.s == "paused":
			return
		order.append(LISTS[int(ans.value)] if ans.s == "picked" else open[0])
	order.append_array(LISTS.filter(func(k: String) -> bool: return not order.has(k)))
	for i in 3:
		if int(entry.ctx.get(key, 0)) > i:
			continue
		if not _give_up(ex, engine, entry, "%s_%d" % [key, i], str(order[i]), func(_pid: int, _many: int) -> int: return i + 1):
			return
		entry.ctx[key] = i + 1
		st.move_group += 1


## Each player sacrifices so many permanents of that kind, all at once; false while a question is open.
static func _give_up(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String, kind: String, how_many: Callable) -> bool:
	var plan := {}
	for i in _seats(engine, engine.state.active_player_id):
		var has := _of(engine, int(i)).filter(func(o: GameObject) -> bool: return _is(engine, o, kind))
		plan[i] = [has.filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o)), int(how_many.call(int(i), has.size()))]
	var got: Variant = _each_picks(ex, engine, entry, key, plan, "Sacrifice %%d %s%s" % [kind, "s"], )
	if got == null:
		return false
	for o in got:
		engine.state.zones.sacrifice((o as GameObject).object_id)
	return true


static func _third(n: int) -> int:
	return ceili(maxi(0, n) / 3.0)


static func _pox(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var st := engine.state
	if int(entry.ctx.get(key, 0)) < 1:
		var all := _seats(engine, st.active_player_id)
		var loss := all.map(func(i: int) -> int: return _third(st.players[i].life))
		for i in all.size():
			if int(loss[i]) > 0:
				_do(ex, engine, entry, source, "LOSE_LIFE", {"n": int(loss[i]), "who": "PID_%d" % int(all[i])})
		entry.ctx[key] = 1
	if int(entry.ctx[key]) < 2:
		var plan := {}
		for i in _seats(engine, st.active_player_id):
			var hand := _in(engine, HAND, int(i))
			plan[i] = [hand, _third(hand.size())]
		var thrown: Variant = _each_picks(ex, engine, entry, key + "_hand", plan, "Discard %d cards")
		if thrown == null:
			return
		for o in thrown:
			engine.discard_card((o as GameObject).owner_id, (o as GameObject).object_id)
		entry.ctx[key] = 2
	for step in [[3, "creature"], [4, "land"]]:
		if int(entry.ctx[key]) < int(step[0]):
			st.move_group += 1
			if not _give_up(ex, engine, entry, "%s_%s" % [key, step[1]], str(step[1]), func(_pid: int, many: int) -> int: return _third(many)):
				return
			entry.ctx[key] = int(step[0])


static func _split_lands(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var doomed: Array = []
	var spared: Array = []
	var plans := {}
	for i in _seats(engine, engine.state.active_player_id):
		var lands := _of(engine, int(i)).filter(func(o: GameObject) -> bool: return engine._is_land(o) and not o.is_token)
		var piles: Variant = _two_piles(ex, engine, entry, int(i), "%s_%d" % [key, int(i)], lands)
		if piles == null:
			return
		plans[i] = piles
	for i in plans:
		var foe := engine.next_opponent(int(i))
		var piles2: Array = plans[i]
		var at := _which_pile(ex, engine, entry, foe, "%s_%d_pile" % [key, int(i)], "Which pile of %s's lands is destroyed? The other one is tapped." % engine.state.players[int(i)].name, piles2,
			0 if _total(engine, piles2[0]) >= _total(engine, piles2[1]) else 1)
		if at < 0:
			return
		doomed.append_array(piles2[at])
		spared.append_array(piles2[1 - at])
	if not doomed.is_empty():
		_do(ex, engine, entry, null, "DESTROY_ALL", {"query": {"ids": _ids(doomed)}})
	if not spared.is_empty():
		_do(ex, engine, entry, null, "TAP_EACH", {"query": {"ids": _ids(spared)}})


static func _parley(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var pid := entry.controller_id
	var cards := _exiled(engine, entry, true)
	if cards.is_empty():
		return
	var piles: Variant = _two_piles(ex, engine, entry, engine.next_opponent(pid), key, cards)
	if piles == null:
		return
	var at := _which_pile(ex, engine, entry, pid, key + "_pile", "Which pile do you put onto the battlefield? The other goes to the graveyards.", piles, 0 if _total(engine, piles[0]) >= _total(engine, piles[1]) else 1)
	if at < 0:
		return
	for o in piles[at]:
		engine.state.zones.move((o as GameObject).object_id, BF, pid)
	for o in piles[1 - at]:
		engine.state.zones.move((o as GameObject).object_id, GY, (o as GameObject).owner_id)


static func _insights(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var pid := entry.controller_id
	var got: Array = []
	for i in _seats(engine, pid):
		if int(i) == pid:
			continue
		var open: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "SHOWN").filter(func(o: GameObject) -> bool: return not (o.definition as CardDefinition).is_land() and not got.has(o))
		var one: Variant = _pick(ex, engine, entry, int(i), "%s_%d" % [key, int(i)], "Choose a nonland card. %s puts it into their hand." % engine.state.players[pid].name, _by_worth(engine, open, false), false)
		if one is String:
			return
		if one != null:
			got.append(one)
	for o in got:
		engine.state.zones.move((o as GameObject).object_id, HAND, pid)


## Bids go round until everybody else has passed. entry.ctx[key]: {high, by, at (the seat to speak), passed, step}
static func _bid(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	if not entry.ctx.has(key):
		var against := pid
		if p.has("against"):
			var spell := AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(p["against"])])) if int(p["against"]) < entry.targets.size() else null
			if spell == null:
				return
			against = spell.controller_id
		var seats := _seats(engine, pid).filter(func(i: int) -> bool: return not p.has("against") or i in [pid, against])
		var start := int(p["start"]) if not p["start"] is String else -1
		if start < 0:
			var first := ex._ask(engine, entry, pid, key + "_start", "Start the bidding: how much life do you bid?", _numbers(0, _limit(engine, pid, 0)), false)
			if first.s == "paused":
				return
			start = int(first.value) if first.s == "picked" else mini(2, maxi(0, st.players[pid].life - 1))
		_tell(engine, pid, "%s bids %d life." % [st.players[pid].name, start])
		entry.ctx[key] = {"high": start, "by": pid, "seats": seats, "at": 1, "step": 0}
	var now: Dictionary = entry.ctx[key]
	var round_of: Array = now["seats"]
	while true:
		var who := int(round_of[int(now["at"]) % round_of.size()])
		if who == int(now["by"]):
			break
		var high := int(now["high"])
		var ans := ex._ask(engine, entry, who, "%s_%d" % [key, int(now["step"])], "The high bid is %d life, by %s. Top it?" % [high, st.players[int(now["by"])].name],
			[{"value": -1, "label": "Pass", "detail": ""}] + _numbers(high + 1, _limit(engine, who, high)), false)
		if ans.s == "paused":
			return
		## (a bot goes as far as a sixth of its life)
		var bid := int(ans.value) if ans.s == "picked" else (high + 1 if (high + 1) * 6 <= st.players[who].life else -1)
		if bid > high:
			now["high"] = bid
			now["by"] = who
			_tell(engine, who, "%s bids %d life." % [st.players[who].name, bid])
		now["at"] = int(now["at"]) + 1
		now["step"] = int(now["step"]) + 1
	var winner := int(now["by"])
	if int(now["high"]) > 0:
		_do(ex, engine, entry, source, "LOSE_LIFE", {"n": int(now["high"]), "who": "PID_%d" % winner})
	if bool(p.get("only_you", false)) and winner != pid:
		return
	_then(entry, (p["then"] as Array).map(func(row: Dictionary) -> Dictionary:
		var params: Dictionary = (row["params"] as Dictionary).duplicate(true)
		if str(params.get("who", "")) == "WINNER":
			params["who"] = "PID_%d" % winner
		return {"kind": row["kind"], "params": params}))


static func _foe_sorts(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var cards: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, str(p["cards"])) if p.has("cards") else \
		entry.targets.map(func(t: Variant) -> GameObject: return st.objects.get(int(t))).filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == GY)
	entry.ctx["last_moved"] = 0
	if cards.is_empty():
		return
	var chosen: Array = []
	if not (p.has("all_if") and ex._cond_holds(engine, entry, source, p["all_if"])):
		var where := {"STAY": "stay in the graveyard", "HAND": "go to their hand", "BOTTOM": "go to the bottom of their library"}
		var got: Variant = _pick_many(ex, engine, entry, engine.next_opponent(pid), key, "Choose what will %s; %s gets the rest %s" % [where[str(p["picked"])], st.players[pid].name,
			"onto the battlefield" if str(p["rest"]) == "BATTLEFIELD" else "in hand"], _by_worth(engine, cards, true), mini(int(p["n"]), cards.size()), true)
		if got == null:
			return
		chosen = got
	for o in cards:
		var card := o as GameObject
		match str(p["picked"] if chosen.has(card) else p["rest"]):
			"HAND":
				st.zones.move(card.object_id, HAND, card.owner_id)
			"BOTTOM":
				engine.put_library_bottom(card.object_id, card.owner_id)
			"BATTLEFIELD":
				var back: GameObject = st.zones.move(card.object_id, BF, pid)
				if back != null and back.zone == BF:
					if bool(p.get("tapped", false)):
						engine.land_tapped(back)
					entry.ctx["last_moved"] = back.object_id


static func _about_face(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject) -> void:
	var st := engine.state
	var cs := st.combat as CombatState
	if cs == null:
		return
	var ids: Array = Array(cs.attacker_ids).duplicate()
	for id in ids:
		cs.leave(int(id))
		var o: GameObject = st.objects.get(int(id))
		if o != null:
			engine.untap(o)
	_do(ex, engine, entry, source, "ADDITIONAL_PHASES", {"phases": ["COMBAT"]})
	var them := st.active_player_id
	for rule in [{"must": "attack"}, {"no_attack_seat": entry.controller_id, "reach": "BOTH"}]:
		st.orders.append({"who": them, "turns": st.players[them].turns_taken - 1, "combat": st.combats_this_turn + 1, "ids": ids, "rule": rule})


static func _chance(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String) -> void:
	var st := engine.state
	var pid := entry.controller_id
	var mine := _by_worth(engine, _of(engine, pid), true)
	for e in (st.stack as MagicStack).entries:
		var on := e as StackEntry
		var spell: GameObject = st.objects.get(on.object_id) if on.kind == StackEntry.Kind.SPELL and on != entry and on.controller_id == pid else null
		if spell != null:
			mine.push_front(spell)
	var one: Variant = _pick(ex, engine, entry, pid, key, "Choose a source you control.", mine, false)
	if one is String or one == null:
		return
	var won := engine.flip_coin(pid, engine.coins_are_won(pid))
	RulesEngine.Events.tell(engine, "EV_COIN", {"player": pid, "is": {"won": won}})
	_tell(engine, pid, "%s %s the flip for %s." % [st.players[pid].name, "wins" if won else "loses", ex._name_of(engine, (one as GameObject).object_id)])
	if won:
		(one as GameObject).marks["next_doubled"] = {"turn": st.turn_number, "used_in": -1}
	else:
		st.prevention.append({"to": "FROM_OBJECT", "object_id": (one as GameObject).object_id, "n": -1, "once": true})


# --- Conditions and amounts -------------------------------------------------------------------------------------------------------------------

static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## ("dealt damage this turn by a Spider you controlled": as they were when they dealt it)
	if how.has("bitten_by"):
		var it := int(ctx.get("object_id", 0))
		return AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE).any(func(e: GameEvent) -> bool:
			var by: Variant = e.payload.get("by")
			return int(e.payload.get("to_object", 0)) == it and by is GameObject and int(e.payload.get("by_seat", (by as GameObject).controller_id)) == source.controller_id \
				and (engine.layers.has_subtype(engine.state, by, str(how["bitten_by"]["subtype"])) or ((by as GameObject).definition as CardDefinition).type_line.contains(str(how["bitten_by"]["subtype"]))))
	return KiteEffects.lets(engine, source, how, ctx)


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	var st := engine.state
	var back: GameObject = st.objects.get(int(entry.ctx.get("last_moved", 0)))
	match str(d.get("expr", "")):
		"BACK_TOUGHNESS":
			return maxi(0, engine.toughness_of(back)) if back != null and back.zone == BF and engine.is_creature_now(back) else 0
		"BACK_WITH_YOU":
			return 1 if back != null and back.zone == BF and back.controller_id == entry.controller_id else 0
		"EVENT_TOP_MV":
			return (entry.ctx.get("object_ids", [entry.ctx.get("object_id", 0)]) as Array).reduce(func(most: int, id: Variant) -> int:
				var card: GameObject = st.objects.get(int(id))
				return maxi(most, RulesEngine.mana_value(card)) if card != null else most, 0)
		"COLOR_PAIRS":
			var pairs := {}
			for o in _of(engine, entry.controller_id):
				var hues := Array((o as GameObject).colors_now())
				if hues.size() == 2:
					hues.sort()
					pairs[str(hues)] = true
			return pairs.size()
		"KW_FOUND":
			return (d["words"] as Array).filter(func(w: Variant) -> bool:
				return _creatures(engine, entry.controller_id).any(func(o: GameObject) -> bool: return engine.has_keyword(o, str(w)))).size()
		"ITS_COUNTERS":
			return (entry.ctx.get("counters", {}) as Dictionary).values().reduce(func(sum: int, n: Variant) -> int: return sum + int(n), 0)
	return KiteEffects.value(ex, engine, entry, source, d)
