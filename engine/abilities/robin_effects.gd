extends RefCounted
## The effects RobinWords writes, asked by FinchEffects after its own:
##   STUN_SOME       {target}: that player's untapped creatures get tapped; you may pay {E} for each one that gets a stun counter
##   ATTACH_SET      {names}: your Equipment with those names go onto the token just made
##   TRADE_DEAD      {query}: everybody's cards of that kind in graveyards for the ones on the battlefield (Living Death)
##   RICHES          {ability}: you draw, the others may; `ability` triggers for each card
##   SHOW_PAIRS      {n, query, key}: reveal up to n such cards from your hand; how many share a mana value goes under NOTED `key`
##   RAID_LIBRARIES  {query}: you find one such card in every library and exile it (ctx.picked_ids)
##   SECRET_PAIR     {target}: you and that player each choose a creature of theirs, then they're sacrificed
##   TOPS_FEED       {name}: the spell enters with a counter for every point of mana value on top of the libraries
##   EPISODE         {target}: a card of your choice from their hand or the top of their library goes to the bottom of it
##   PICKED_LOSS     {whose, by}: a hand is revealed and somebody else chooses what's discarded
##   SCALPEL         {n, who}: exile n from the top, again and again while two of them share a name
##   MILL_TOLL       {life}: for each opponent you mill a card, yours again unless they pay the life
##   TYPE_TURN       {target, types}: tap all their untapped permanents of a type, or untap all their tapped ones
##   NOTE_GIVEN / RESCUED {target}: the card sacrificed for this, brought back later along with the target
##   SWAP_HERDS      {a, b}: two players exchange as many creatures as you choose
##   THREE_PILES     everybody makes three piles and loses one of them at random
##   RISKY           a creature of yours goes to an opponent if you lose a flip
##   DEFLECTED       {n, target}: damage to a player or planeswalker, or to a creature its controller chooses
##   FIVE_HUES       {subtype}: a +1/+1 counter on one of yours of each color; five different ones win the game
##   YARD_ON_TOP     {n}: that many cards from your graveyard on top of your library, the last one chosen on top
##   OVER_BASE       {name}: a counter for each point of power above the base power
##   TUCK_OWN        shuffle a creature you own into your library
##   TOLL_OR_QUIET   {query, cost}: those creatures deal no combat damage this turn unless their controllers pay
##   HITS_HARDER     {target, times}: its combat damage to your opponents until your next turn (marks.hits_harder, DamageMods)
##   BORROW_SHAPE    {target}: ~'s base power and toughness until the end of your next upkeep
##   REBUY_NEXT      {query}: the next such spell you cast from your hand this turn goes back there (GameState.rebuys)
##   KIN_OF_TAPPED   a creature card from your hand that shares a creature type with everything tapped for this
##   CHANT           for each creature you control, one more of it from your library
##   PASS_LEFT       {query}: each player gets a permanent of the player to their right, all chosen by you
##   CHOOSE_COUNTER / THAT_COUNTER {target}: a kind of counter among your permanents, for something without one
##   PEEL            {name, n, link}: you may take a counter off each of n of your creatures
##   STRIP_BARE      {target}: all counters off a permanent or an opponent (COUNTERS_REMOVED)
##   COMMANDER_IN    a commander of yours from the command zone onto the battlefield
##   ONE_UP          the player keeps one untapped creature untapped and taps the others
##   PLAIN_HUE       {who}: lands make mana of the color that player chooses this turn (GameState.plain_hue, TapMana)
##   SPELL_TURNS     {counter}: the spell itself is exiled, then enters with its back face up
##   REINCARNATE     a creature card from the graveyard of the owner of what died comes back to that player
##   CHOOSE_WAY      left or right: who can be attacked until your next turn (GameState.one_way, CombatRules)
##   SHUFFLE_AWAY    {target, query}: that player's permanents go into their owners' libraries
##   WALKER_WARD     your planeswalkers have protection from the player this is about until your next turn
##   HATCH           {name}: a counter comes off ~ in exile; the last one brings it back to the battlefield
## No class_name: preload it (FinchEffects.RobinEffects).

const SwiftEffects := preload("res://engine/abilities/swift_effects.gd")
const KINDS := ["STUN_SOME", "ATTACH_SET", "TRADE_DEAD", "RICHES", "SHOW_PAIRS", "RAID_LIBRARIES", "SECRET_PAIR", "TOPS_FEED", "EPISODE", "PICKED_LOSS", "SCALPEL", "MILL_TOLL",
	"TYPE_TURN", "NOTE_GIVEN", "RESCUED", "SWAP_HERDS", "THREE_PILES", "RISKY", "DEFLECTED", "FIVE_HUES", "YARD_ON_TOP", "OVER_BASE", "TUCK_OWN", "TOLL_OR_QUIET", "HITS_HARDER",
	"BORROW_SHAPE", "REBUY_NEXT", "KIN_OF_TAPPED", "CHANT", "PASS_LEFT", "CHOOSE_COUNTER", "THAT_COUNTER", "PEEL", "STRIP_BARE", "COMMANDER_IN", "ONE_UP", "PLAIN_HUE",
	"SPELL_TURNS", "REINCARNATE", "CHOOSE_WAY", "SHUFFLE_AWAY", "WALKER_WARD", "HATCH"]
const BF := EngineEnums.ZoneId.BATTLEFIELD
const GY := EngineEnums.ZoneId.GRAVEYARD
const HAND := EngineEnums.ZoneId.HAND
const EX := EngineEnums.ZoneId.EXILE
const LIB := EngineEnums.ZoneId.LIBRARY


static func handles(kind: String) -> bool:
	return kind in KINDS or SwiftEffects.handles(kind)


static func _do(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, kind: String, params: Dictionary) -> void:
	var one := AbilityEffect.new()
	one.kind = StringName(kind)
	one.params = params
	ex._apply(engine, entry, source, one)


static func _options_of(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> Array:
	return list.map(func(o: GameObject) -> Dictionary: return ex._card_option(engine, o.object_id))


static func _target(engine: RulesEngine, entry: StackEntry, p: Dictionary, key: String = "target") -> GameObject:
	var i := int(p[key])
	return engine.state.objects.get(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else null


## The player in that target slot, -1 when there is none.
static func _seat(entry: StackEntry, p: Dictionary) -> int:
	var i := int(p["target"])
	return TargetingManager.decode_player(int(entry.targets[i])) if i >= 0 and i < entry.targets.size() else -1


static func _bf(engine: RulesEngine) -> Array:
	return _in(engine, BF, 0).filter(func(o: GameObject) -> bool: return not o.phased_out)


static func _in(engine: RulesEngine, zone: int, pid: int) -> Array:
	return Array(engine.state.zones.get_zone(zone, pid).object_ids).map(func(id: int) -> GameObject: return engine.state.objects.get(id)).filter(func(o: Variant) -> bool: return o != null)


static func _of(engine: RulesEngine, pid: int) -> Array:
	return _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id == pid)


static func _worth(engine: RulesEngine, o: GameObject) -> int:
	return int(engine.kw._value_of(o.object_id))


static func _like(o: GameObject, me: GameObject, q: Dictionary) -> bool:
	return Query._matches(o, me if me != null else o, q)


## Players in turn order from that one on.
static func _seats(engine: RulesEngine, from: int) -> Array:
	var n := engine.state.players.size()
	return range(n).map(func(i: int) -> int: return (from + i) % n).filter(func(i: int) -> bool: return not engine.state.players[i].lost)


## One of them, or null; `auto`: what a bot takes (null: the first). "paused" when the question is open.
static func _pick(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, optional: bool, auto: GameObject = null) -> Variant:
	if list.is_empty():
		return null
	var ans := ex._ask(engine, entry, pid, link, prompt, _options_of(ex, engine, list), optional)
	if ans.s == "paused":
		return "paused"
	if ans.s == "picked":
		return engine.state.objects.get(int(ans.value))
	return (auto if auto != null else list[0]) if ans.s == "auto" else null


## Any number of them up to `most`, null when a question is open.
static func _pick_many(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, link: String, prompt: String, list: Array, most: int, must: bool = false) -> Variant:
	var got: Array = []
	while got.size() < most:
		var open := list.filter(func(o: GameObject) -> bool: return not got.has(o))
		if open.is_empty():
			break
		var one: Variant = _pick(ex, engine, entry, pid, "%s_%d" % [link, got.size()], "%s (%d chosen)" % [prompt, got.size()], open, not must)
		if one is String:
			return null
		if one == null:
			break
		got.append(one)
	return got


static func _best(engine: RulesEngine, list: Array, most: bool = true) -> GameObject:
	var out: GameObject = null
	for o in list:
		if out == null or (_worth(engine, o) > _worth(engine, out)) == most and _worth(engine, o) != _worth(engine, out):
			out = o
	return out


static func _ids(list: Array) -> Array:
	return list.map(func(o: GameObject) -> int: return o.object_id)


static func _creatures(engine: RulesEngine, pid: int) -> Array:
	return _of(engine, pid).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o))


static func _tell(engine: RulesEngine, pid: int, text: String) -> void:
	engine.state.log.append(EngineEnums.EventType.NOTE, pid, {"text": text})


static func _named(ex: AbilityExecutor, engine: RulesEngine, list: Array) -> String:
	return ", ".join(PackedStringArray(list.map(func(o: GameObject) -> String: return ex._name_of(engine, o.object_id)))) if not list.is_empty() else "nothing"


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if SwiftEffects.handles(str(fx.kind)):
		SwiftEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	match str(fx.kind):
		"STUN_SOME":
			var whose := _seat(entry, p)
			if whose < 0:
				return
			if not entry.ctx.has("stun_fresh"):
				entry.ctx["stun_fresh"] = _ids(_creatures(engine, whose).filter(func(o: GameObject) -> bool: return not o.tapped))
				_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": entry.ctx["stun_fresh"]}})
			var tapped: Array = (entry.ctx["stun_fresh"] as Array).map(func(i: int) -> Variant: return st.objects.get(i)).filter(func(o: Variant) -> bool: return o != null and (o as GameObject).zone == BF)
			tapped.sort_custom(func(a: GameObject, b: GameObject) -> bool: return _worth(engine, a) > _worth(engine, b))
			var some: Variant = _pick_many(ex, engine, entry, pid, "stun", "Pay {E} for a stun counter on which creature?", tapped, st.players[pid].energy if whose != pid or engine.interactive_seats.has(pid) else 0)
			if some == null or (some as Array).is_empty():
				return
			st.players[pid].spend_energy((some as Array).size())
			for o in some:
				engine.add_counters(o, "stun", 1, pid)
		"ATTACH_SET":
			var body: GameObject = st.objects.get(int(entry.ctx.get("last_created", 0)))
			if body == null or body.zone != BF:
				return
			for o in _of(engine, pid):
				if _like(o, o, {"subtype": "Equipment"}) and (p["names"] as Array).has(Query.called(o).to_lower()) and engine.attachment_ok(o, body):
					AbilityExecutor.AttachEffects.put_on(engine, o, body.object_id)
		"TRADE_DEAD":
			var back := {}
			for seat in _seats(engine, st.active_player_id):
				back[seat] = []
				for o in _in(engine, GY, int(seat)).filter(func(c: GameObject) -> bool: return _like(c, c, p["query"])):
					var out: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
					if out != null and out.zone == EX:
						(back[seat] as Array).append(out.object_id)
			for o in _bf(engine).filter(func(c: GameObject) -> bool: return _like(c, c, p["query"]) and engine.can_be_sacrificed(c)):
				st.zones.sacrifice((o as GameObject).object_id)
			for seat in back:
				for id in back[seat]:
					if st.objects.has(int(id)):
						st.zones.move(int(id), BF, int(seat))
		"RICHES":
			if not entry.ctx.has("riches"):
				entry.ctx["riches"] = 1 if engine.draw_card(pid) != null else 0
			var takers: Array = []
			for seat in _seats(engine, pid).filter(func(i: int) -> bool: return i != pid):
				var ans := ex._ask_yes_no(engine, entry, int(seat), "riches_%d" % int(seat), "Draw a card? Each card drawn this way makes %s deal damage to a random opponent of %s." % [ex._name_of(engine, entry.source_id), st.players[pid].name])
				if ans.s == "paused":
					return
				if ans.s == "picked" and bool(ans.value):
					takers.append(int(seat))
			for seat in takers:
				entry.ctx["riches"] = int(entry.ctx["riches"]) + (1 if engine.draw_card(int(seat)) != null else 0)
			for _i in int(entry.ctx["riches"]):
				_do(ex, engine, entry, source, "REFLEXIVE", {"ability": p["ability"]})
		"SHOW_PAIRS":
			var hand := _in(engine, HAND, pid).filter(func(o: GameObject) -> bool: return _like(o, o, p["query"]))
			var alike := func(list: Array) -> Array: return list.filter(func(o: GameObject) -> bool: return list.any(func(q: GameObject) -> bool: return q != o and RulesEngine.mana_value(q) == RulesEngine.mana_value(o)))
			var shown: Variant = _pick_many(ex, engine, entry, pid, "pairs", "Reveal a nonland card? Each that shares its mana value with another makes a Treasure", hand if engine.interactive_seats.has(pid) else alike.call(hand), int(p["n"]))
			if shown == null:
				return
			if not (shown as Array).is_empty():
				_tell(engine, pid, "%s reveals %s." % [st.players[pid].name, _named(ex, engine, shown)])
			entry.ctx["noted_" + str(p["key"])] = (alike.call(shown) as Array).size()
		"RAID_LIBRARIES":
			var loot: Array = []
			for seat in _seats(engine, pid):
				var there: Array = Array(AbilityExecutor.SearchEffects.open(engine, pid, int(seat))).map(func(i: int) -> Variant: return st.objects.get(i)).filter(func(o: Variant) -> bool:
					return o != null and _like(o, o, p["query"]))
				var one: Variant = _pick(ex, engine, entry, pid, "raid_%d" % int(seat), "Exile which card from %s's library? You may cast it for free." % st.players[int(seat)].name, there, true, _best(engine, there))
				if one is String:
					return
				if one != null:
					loot.append(one)
			var out: Array = []
			for o in loot:
				var gone: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if gone != null and gone.zone == EX:
					out.append(gone.object_id)
					ex._remember_exiled(engine, entry, gone)
			for seat in _seats(engine, pid):
				engine.shuffle_library(int(seat))
			entry.ctx["picked_ids"] = out
		"SECRET_PAIR":
			var prey := _seat(entry, p)
			var herd := _creatures(engine, prey) if prey >= 0 else []
			var doomed: Array = []
			for seat in [pid, prey]:
				var one: Variant = _pick(ex, engine, entry, int(seat), "secret_%d" % int(seat), "Secretly choose a creature %s controls. It will be sacrificed." % st.players[prey].name, herd, false, _best(engine, herd, int(seat) == pid)) if not herd.is_empty() else null
				if one is String:
					return
				if one != null and not doomed.has(one):
					doomed.append(one)
			for o in doomed:
				if engine.can_be_sacrificed(o):
					st.zones.sacrifice((o as GameObject).object_id)
		"TOPS_FEED":
			var total := 0
			for seat in _seats(engine, st.active_player_id):
				var lib := _in(engine, LIB, int(seat))
				if not lib.is_empty():
					total += RulesEngine.mana_value(lib[0])
					_tell(engine, int(seat), "%s reveals %s." % [st.players[int(seat)].name, ex._name_of(engine, (lib[0] as GameObject).object_id)])
			var spell: GameObject = st.objects.get(entry.source_id)
			if spell != null and spell.zone == EngineEnums.ZoneId.STACK and total > 0:
				(spell.marks.get_or_add("enter_with", []) as Array).append({"name": str(p["name"]), "n": total})
		"EPISODE":
			var bare := _seat(entry, p)
			if bare < 0:
				return
			var cards := _in(engine, HAND, bare)
			cards.append_array(_in(engine, LIB, bare).slice(0, 1))
			if not entry.ctx.has("episode"):
				entry.ctx["episode"] = true
				_tell(engine, bare, "%s reveals %s (the last one from the top of their library)." % [st.players[bare].name, _named(ex, engine, cards)])
			var low: Variant = _pick(ex, engine, entry, pid, "episode", "Put which card on the bottom of %s's library?" % st.players[bare].name, cards, false, _best(engine, cards))
			if low is GameObject:
				engine.put_library_bottom((low as GameObject).object_id, bare)
		"PICKED_LOSS":
			var losers: Array = ex._players_for(engine, entry, str(p["whose"]))
			var judges: Array = ex._players_for(engine, entry, str(p["by"]))
			if losers.is_empty() or judges.is_empty():
				return
			var hold := _in(engine, HAND, int(losers[0]))
			if not entry.ctx.has("loss_%d" % int(losers[0])):
				entry.ctx["loss_%d" % int(losers[0])] = true
				_tell(engine, int(losers[0]), "%s reveals their hand: %s." % [st.players[int(losers[0])].name, _named(ex, engine, hold)])
			var lost: Variant = _pick(ex, engine, entry, int(judges[0]), "loss_pick_%d" % int(losers[0]), "%s discards which card?" % st.players[int(losers[0])].name, hold, false, _best(engine, hold))
			if lost is GameObject:
				engine.discard_card(int(losers[0]), (lost as GameObject).object_id)
		"SCALPEL":
			for raw in ex._players_for(engine, entry, str(p["who"])):
				for _i in 200:
					var top := _in(engine, LIB, int(raw)).slice(0, int(p["n"]))
					if top.is_empty():
						break
					var names := top.map(func(o: GameObject) -> String: return Query.called(o))
					for o in top:
						st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
					if not names.any(func(n: String) -> bool: return n != "" and names.count(n) > 1):
						break
		"MILL_TOLL":
			for seat in _seats(engine, pid).filter(func(i: int) -> bool: return i != pid):
				var key := "mill_toll_%d" % int(seat)
				if entry.ctx.has(key + "_done"):
					continue
				if not entry.ctx.has(key):
					entry.ctx["milled_cards"] = []
					_do(ex, engine, entry, source, "MILL", {"n": 1})
					var got: Array = entry.ctx.get("milled_cards", [])
					entry.ctx[key] = (got[0] as GameObject).object_id if not got.is_empty() else 0
				var card: GameObject = st.objects.get(int(entry.ctx[key]))
				if card != null and card.zone == GY:
					var able: bool = st.players[int(seat)].can_pay(int(p["life"]))
					var ans := ex._ask_yes_no(engine, entry, int(seat), key, "Pay %d life? If you don't, %s puts %s into their hand." % [int(p["life"]), st.players[pid].name, ex._name_of(engine, card.object_id)], [card.object_id]) if able else {"s": "auto"}
					if ans.s == "paused":
						return
					var pays: bool = bool(ans.value) if ans.s == "picked" else able and RulesEngine.mana_value(card) >= 4 and st.players[int(seat)].life > 15
					if pays:
						engine.pay_life(int(seat), int(p["life"]))
					else:
						st.zones.move(card.object_id, HAND, card.owner_id)
				entry.ctx[key + "_done"] = true
		"TYPE_TURN":
			var them := _seat(entry, p)
			if them < 0:
				return
			var ways: Array = []
			var best := ""
			var most := -1
			for kind in p["types"]:
				for how in ["TAP", "UNTAP"]:
					var hits := _of(engine, them).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": str(kind)}) and o.tapped == (how == "UNTAP"))
					ways.append({"value": "%s %s" % [how, kind], "label": "%s all %ss" % [str(how).capitalize(), kind], "detail": "%d of them" % hits.size()})
					if (how == "UNTAP") == (them == pid) and hits.size() > most:
						most = hits.size()
						best = "%s %s" % [how, kind]
			var ans := ex._ask(engine, entry, pid, "type_turn", "Tap or untap which permanents of %s?" % st.players[them].name, ways)
			if ans.s == "paused":
				return
			var way := (str(ans.value) if ans.s == "picked" else best).split(" ")
			_do(ex, engine, entry, source, "%s_EACH" % way[0], {"query": {"ids": _ids(_of(engine, them).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": way[1]})))}})
		"NOTE_GIVEN":
			for was in (entry.ctx.get("tally_cost", []) as Array):
				for o in st.objects.values():
					if was is GameObject and o is GameObject and (o as GameObject).linked_from == (was as GameObject).object_id:
						entry.ctx["given_card"] = (o as GameObject).object_id
		"RESCUED":
			for id in [int(entry.targets[int(p["target"])]) if int(p["target"]) < entry.targets.size() else 0, int(entry.ctx.get("given_card", 0))]:
				var card: GameObject = st.objects.get(id)
				if card != null and card.zone == GY:
					st.zones.move(card.object_id, BF, pid)
		"SWAP_HERDS":
			_swap_herds(ex, engine, entry, p)
		"THREE_PILES":
			_three_piles(ex, engine, entry)
		"RISKY":
			var mine := _creatures(engine, pid)
			var beast: Variant = _pick(ex, engine, entry, pid, "risky", "Put which creature you control at stake?", mine, false, _best(engine, mine, false))
			if beast is String:
				return
			var foes := _seats(engine, pid).filter(func(i: int) -> bool: return i != pid)
			var to := int(foes[0]) if not foes.is_empty() else -1
			if foes.size() > 1:
				var ans := ex._ask(engine, entry, pid, "risky_to", "Which opponent gets it if you lose the flip?", foes.map(func(i: int) -> Dictionary: return {"value": i, "label": st.players[i].name}))
				if ans.s == "paused":
					return
				to = int(ans.value) if ans.s == "picked" else to
			if not engine.flip_coin(pid) and beast != null and to >= 0:
				AbilityExecutor.Holding.give(engine, entry, beast, to)
		"DEFLECTED":
			_deflected(ex, engine, entry, source, p)
		"FIVE_HUES":
			var marked: Array = []
			for hue in ["W", "U", "B", "R", "G"]:
				var fits := _of(engine, pid).filter(func(o: GameObject) -> bool: return _like(o, o, {"subtype": str(p["subtype"])}) and Array(o.colors_now()).has(hue))
				var fresh := fits.filter(func(o: GameObject) -> bool: return not marked.has(o))
				var one: Variant = _pick(ex, engine, entry, pid, "hue_%s" % hue, "Put a +1/+1 counter on which %s %s?" % [{"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}[hue], str(p["subtype"])], fits, false, fresh[0] if not fresh.is_empty() else null)
				if one is String:
					return
				if one != null:
					marked.append(one)
			var got := {}
			for o in marked:
				var before := int((o as GameObject).counters.get("+1/+1", 0))
				engine.add_counters(o, "+1/+1", 1, pid)
				if int((o as GameObject).counters.get("+1/+1", 0)) > before:
					got[(o as GameObject).object_id] = true
			if got.size() >= 5:
				_do(ex, engine, entry, source, "WIN_GAME", {})
		"YARD_ON_TOP":
			var yard := _in(engine, GY, pid)
			var up: Variant = _pick_many(ex, engine, entry, pid, "yard_top", "Put which card on top of your library? The last one chosen ends up on top", yard, int(p["n"]), true)
			for o in up if up != null else []:
				st.zones.move((o as GameObject).object_id, LIB, (o as GameObject).owner_id)
		"OVER_BASE":
			for o in _creatures(engine, pid):
				var over := engine.power_of(o) - int(engine.layers.snapshot(st, o).get("base_power", engine.power_of(o)))
				if over > 0:
					engine.add_counters(o, str(p["name"]), over, pid)
		"TUCK_OWN":
			var own := _bf(engine).filter(func(o: GameObject) -> bool: return o.owner_id == pid and engine.is_creature_now(o))
			var tuck: Variant = _pick(ex, engine, entry, pid, "tuck_own", "Shuffle which creature you own into your library?", own, false, _best(engine, own, false))
			if tuck is GameObject:
				st.zones.move((tuck as GameObject).object_id, LIB, pid)
				engine.shuffle_library(pid)
		"TOLL_OR_QUIET":
			var quiet: Array = []
			var price := ManaCost.parse(str(p["cost"]))
			for o in _bf(engine).filter(func(c: GameObject) -> bool: return _like(c, source, p["query"])):
				var who: int = (o as GameObject).controller_id
				var able := engine.can_afford(who, price)
				var ans := ex._ask_yes_no(engine, entry, who, "quiet_%d" % (o as GameObject).object_id, "Pay %s? If you don't, %s deals no combat damage this turn." % [str(p["cost"]), ex._name_of(engine, (o as GameObject).object_id)], [(o as GameObject).object_id]) if able else {"s": "auto"}
				if ans.s == "paused":
					return
				var paid := "quiet_paid_%d" % (o as GameObject).object_id
				if not entry.ctx.has(paid):
					entry.ctx[paid] = able and (bool(ans.value) if ans.s == "picked" else true) and engine.pay_now(who, price)
				if not bool(entry.ctx[paid]):
					quiet.append((o as GameObject).object_id)
			for id in quiet:
				_do(ex, engine, entry, source, "SHIELD", {"combat": true, "from": {"oid": int(id)}, "to": {"object": {}, "player": "ANY"}})
		"HITS_HARDER":
			var loud := _target(engine, entry, p)
			if loud != null and loud.zone == BF:
				(loud.marks.get_or_add("hits_harder", []) as Array).append({"by": pid, "turns": st.players[pid].turns_taken, "times": int(p["times"])})
		"BORROW_SHAPE":
			var model := _target(engine, entry, p)
			if model != null and model.zone == BF and source != null and source.zone == BF:
				_do(ex, engine, entry, source, "PUMP", {"self": true, "power": 0, "toughness": 0, "keywords": [], "base_pt": [engine.power_of(model), engine.toughness_of(model)], "duration": {"until": "NEXT_UPKEEP_END"}})
		"REBUY_NEXT":
			st.rebuys.append({"pid": pid, "turn": st.turn_number, "query": p["query"]})
		"KIN_OF_TAPPED":
			var given: Array = (entry.ctx.get("tally_cost", []) as Array).filter(func(o: Variant) -> bool: return o is GameObject)
			var kin := _in(engine, HAND, pid).filter(func(c: GameObject) -> bool: return _like(c, c, {"type": "creature"}) and not given.is_empty() \
				and given.all(func(o: GameObject) -> bool: return ex._shares_creature_type(engine, c, o)))
			var in_: Variant = _pick(ex, engine, entry, pid, "kin_in", "Put which creature card onto the battlefield?", kin, true, _best(engine, kin))
			if in_ is GameObject:
				st.zones.move((in_ as GameObject).object_id, BF, pid)
		"CHANT":
			var wanted := {}
			for o in _creatures(engine, pid):
				var n := Query.called(o)
				if n != "":
					wanted[n] = int(wanted.get(n, 0)) + 1
			var found: Array = []
			while true:
				var fits: Array = Array(AbilityExecutor.SearchEffects.open(engine, pid, pid)).map(func(i: int) -> Variant: return st.objects.get(i)).filter(func(o: Variant) -> bool:
					if o == null or found.has(o) or not _like(o, o, {"type": "creature"}):
						return false
					var its := Query.called(o)
					return found.filter(func(q: GameObject) -> bool: return Query.called(q) == its).size() < int(wanted.get(its, 0)))
				var one: Variant = _pick(ex, engine, entry, pid, "chant_%d" % found.size(), "Put which creature card onto the battlefield? (%d chosen)" % found.size(), fits, true)
				if one is String:
					return
				if one == null:
					break
				found.append(one)
			for o in found:
				st.zones.move((o as GameObject).object_id, BF, pid)
			engine.shuffle_library(pid)
		"PASS_LEFT":
			var seats := _seats(engine, pid)
			var gets := {}
			for i in seats.size():
				var right := int(seats[(i - 1 + seats.size()) % seats.size()])
				if right == int(seats[i]):
					return
				var there := _of(engine, right).filter(func(o: GameObject) -> bool: return _like(o, source, p["query"]))
				var one: Variant = _pick(ex, engine, entry, pid, "pass_%d" % int(seats[i]), "%s gains control of which permanent of %s?" % [st.players[int(seats[i])].name, st.players[right].name], there, false, _best(engine, there, int(seats[i]) == pid))
				if one is String:
					return
				if one != null:
					gets[(one as GameObject).object_id] = int(seats[i])
			for id in gets:
				AbilityExecutor.Holding.give(engine, entry, st.objects[int(id)], int(gets[id]))
		"CHOOSE_COUNTER":
			var kinds: Array = []
			for o in _of(engine, pid):
				for c in (o as GameObject).counters:
					if int((o as GameObject).counters[c]) > 0 and not kinds.has(str(c)):
						kinds.append(str(c))
			var ans := ex._ask(engine, entry, pid, "counter_kind", "Choose a kind of counter on a permanent you control.", kinds.map(func(k: String) -> Dictionary: return {"value": k, "label": "%s counter" % k}))
			if ans.s != "paused":
				entry.ctx["counter_kind"] = str(ans.value) if ans.s == "picked" else (str(kinds[0]) if not kinds.is_empty() else "")
		"THAT_COUNTER":
			var gets := _target(engine, entry, p)
			var kind := str(entry.ctx.get("counter_kind", ""))
			if kind != "" and gets != null and gets.zone == BF and int(gets.counters.get(kind, 0)) <= 0:
				engine.add_counters(gets, kind, 1, pid)
		"PEEL":
			entry.choices[str(p["link"])] = false
			var with := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return int(o.counters.get(str(p["name"]), 0)) > 0)
			with.sort_custom(func(a: GameObject, b: GameObject) -> bool: return int(a.counters[str(p["name"])]) > int(b.counters[str(p["name"])]))
			var off: Variant = _pick_many(ex, engine, entry, pid, "peel", "Remove a %s counter from which creature? It takes %d" % [str(p["name"]), int(p["n"])], with, int(p["n"])) if with.size() >= int(p["n"]) else []
			if off == null:
				entry.choices.erase(str(p["link"]))
				return
			if (off as Array).size() == int(p["n"]):
				_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"name": p["name"], "n": 1, "each": {"ids": _ids(off)}})
				entry.choices[str(p["link"])] = true
		"STRIP_BARE":
			entry.ctx["counters_removed"] = 0
			var i := int(p["target"])
			var id := int(entry.targets[i]) if i < entry.targets.size() else 0
			var seat := TargetingManager.decode_player(id)
			if seat >= 0:
				var them: PlayerState = st.players[seat]
				entry.ctx["counters_removed"] = them.poison + them.energy + them.experience + them.rad
				them.poison = 0
				them.energy = 0
				them.experience = 0
				them.rad = 0
			elif st.objects.has(id) and (st.objects[id] as GameObject).zone == BF:
				var sum := 0
				for c in (st.objects[id] as GameObject).counters.values():
					sum += int(c)
				if sum > 0:
					_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"all": true, "any_kind": true, "target": i})
				entry.ctx["counters_removed"] = sum
		"COMMANDER_IN":
			var chiefs := _in(engine, EngineEnums.ZoneId.COMMAND, pid).filter(func(o: GameObject) -> bool: return o.is_commander and o.owner_id == pid)
			var chief: Variant = _pick(ex, engine, entry, pid, "commander_in", "Put which commander onto the battlefield?", chiefs, true, _best(engine, chiefs))
			entry.ctx["last_moved"] = 0
			if chief is GameObject:
				var here: GameObject = st.zones.move((chief as GameObject).object_id, BF, pid)
				entry.ctx["last_moved"] = here.object_id if here != null and here.zone == BF else 0
		"ONE_UP":
			var ready := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return not o.tapped)
			var kept: Variant = _pick(ex, engine, entry, pid, "one_up_%d" % pid, "Which creature stays untapped?", ready, false, _best(engine, ready))
			if kept is String or ready.is_empty():
				return
			_do(ex, engine, entry, source, "TAP_EACH", {"query": {"ids": _ids(ready.filter(func(o: GameObject) -> bool: return o != kept))}})
		"PLAIN_HUE":
			for raw in ex._players_for(engine, entry, str(p["who"])):
				var tally := {"W": 0, "U": 0, "B": 0, "R": 0, "G": 0}
				for o in _in(engine, HAND, int(raw)) + _of(engine, int(raw)):
					for c in (o as GameObject).colors_now():
						if tally.has(str(c)):
							tally[str(c)] += 1
				var order: Array = tally.keys()
				order.sort_custom(func(a: String, b: String) -> bool: return int(tally[a]) > int(tally[b]))
				var names := {"W": "White", "U": "Blue", "B": "Black", "R": "Red", "G": "Green"}
				var ans := ex._ask(engine, entry, int(raw), "plain_hue", "All lands make mana of which color this turn?", order.map(func(c: String) -> Dictionary: return {"value": c, "label": names[c]}))
				if ans.s == "paused":
					return
				st.plain_hue = {"turn": st.turn_number, "hue": str(ans.value) if ans.s == "picked" else str(order[0])}
				ex._note(engine, int(raw), "Lands make only %s mana this turn." % str(names[st.plain_hue.hue]).to_lower())
		"SPELL_TURNS":
			var spell: GameObject = st.objects.get(entry.object_id)
			if spell == null:
				return
			var gone: GameObject = st.zones.move(spell.object_id, EX, spell.owner_id)
			if gone == null or gone.zone != EX or not CatalogEffects.turn_over(gone):
				return
			(gone.marks.get_or_add("enter_with", []) as Array).append({"name": str(p["counter"]), "n": 1})
			st.zones.move(gone.object_id, BF, gone.owner_id)
		"REINCARNATE":
			var fell: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
			if fell == null:
				fell = engine.as_it_left(int(entry.ctx.get("object_id", 0))).get("old")
			if fell == null:
				return
			var cards := _in(engine, GY, fell.owner_id).filter(func(o: GameObject) -> bool: return _like(o, o, {"type": "creature"}))
			var back: Variant = _pick(ex, engine, entry, pid, "reincarnate", "Return which creature card to %s's side of the battlefield?" % st.players[fell.owner_id].name, cards, false, _best(engine, cards, fell.owner_id == pid))
			if back is GameObject:
				st.zones.move((back as GameObject).object_id, BF, fell.owner_id)
		"CHOOSE_WAY":
			var ans := ex._ask(engine, entry, pid, "way", "Each player can attack only the nearest opponent on their ...", [{"value": 1, "label": "Left"}, {"value": -1, "label": "Right"}])
			## (a permanent whose own rule asks about it keeps it: Mystic Barrier, CombatRules.may_attack)
			if ans.s != "paused" and source != null and source.definition is CardDefinition and bool(KeywordRules.static_of(source.definition, "one_way", false)):
				source.marks["way"] = int(ans.value) if ans.s == "picked" else 1
			elif ans.s != "paused":
				st.one_way = {"way": int(ans.value) if ans.s == "picked" else 1, "by": pid, "turns": st.players[pid].turns_taken}
		"HATCH":
			if source == null or source.zone != EX or int(source.counters.get(str(p["name"]), 0)) <= 0:
				return
			source.counters[str(p["name"])] = int(source.counters[str(p["name"])]) - 1
			if int(source.counters[str(p["name"])]) <= 0:
				st.zones.move(source.object_id, BF, pid)
		"WALKER_WARD":
			var foe := RulesEngine.PlayerWards._named(ex, engine, entry)
			if foe >= 0:
				_do(ex, engine, entry, source, "PUMP", {"each": {"type": "planeswalker", "controller": "SOURCE_CONTROLLER"}, "power": 0, "toughness": 0,
					"keywords": ["Protection from player %d" % foe], "duration": "UNTIL_YOUR_NEXT_TURN"})
		"SHUFFLE_AWAY":
			## ("that creature's owner shuffles it into their library")
			if bool(p.get("trigger_object", false)):
				var it: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
				if it != null and it.zone == BF:
					var home := it.owner_id
					st.zones.move(it.object_id, LIB, home)
					engine.shuffle_library(home)
				return
			var whose := _seat(entry, p)
			var owners := {}
			for o in _of(engine, whose).filter(func(c: GameObject) -> bool: return _like(c, c, p["query"])) if whose >= 0 else []:
				owners[(o as GameObject).owner_id] = true
				st.zones.move((o as GameObject).object_id, LIB, (o as GameObject).owner_id)
			for who in owners:
				engine.shuffle_library(int(who))


## "Choose any number of creatures target player controls. Choose the same number of creatures another target player controls. Those players
## exchange control of those creatures." A bot trades its worst for their best as long as that pays.
static func _swap_herds(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, p: Dictionary) -> void:
	var pid := entry.controller_id
	var a := _seat(entry, {"target": p["a"]})
	var b := _seat(entry, {"target": p["b"]})
	if a < 0 or b < 0 or a == b:
		return
	var herds: Array = [_creatures(engine, a), _creatures(engine, b)]
	var some: Array = []
	var others: Array = []
	if engine.interactive_seats.has(pid):
		var first: Variant = _pick_many(ex, engine, entry, pid, "herd_a", "Swap which creature of %s?" % engine.state.players[a].name, herds[0], (herds[1] as Array).size())
		if first == null:
			return
		var second: Variant = _pick_many(ex, engine, entry, pid, "herd_b", "For which creature of %s? It takes %d" % [engine.state.players[b].name, (first as Array).size()], herds[1], (first as Array).size(), true)
		if second == null:
			return
		some = first
		others = second
	elif pid in [a, b]:
		var mine: Array = herds[0 if pid == a else 1]
		var theirs: Array = herds[1 if pid == a else 0]
		mine.sort_custom(func(x: GameObject, y: GameObject) -> bool: return _worth(engine, x) < _worth(engine, y))
		theirs.sort_custom(func(x: GameObject, y: GameObject) -> bool: return _worth(engine, x) > _worth(engine, y))
		var n := 0
		while n < mini(mine.size(), theirs.size()) and _worth(engine, theirs[n]) > _worth(engine, mine[n]):
			n += 1
		some = (mine if pid == a else theirs).slice(0, n)
		others = (theirs if pid == a else mine).slice(0, n)
	if some.size() != others.size():
		return
	for o in some:
		AbilityExecutor.Holding.give(engine, entry, o, b)
	for o in others:
		AbilityExecutor.Holding.give(engine, entry, o, a)


## "Starting with you, each player separates all permanents they control into three piles. Then each player chooses one of their piles at random
## and sacrifices those permanents."
static func _three_piles(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	var st := engine.state
	var piles := {}
	for seat in _seats(engine, entry.controller_id):
		var all := _of(engine, int(seat))
		if not engine.interactive_seats.has(int(seat)):
			all.sort_custom(func(x: GameObject, y: GameObject) -> bool: return _worth(engine, x) > _worth(engine, y))
			var three: Array = [[], [], []]
			for i in all.size():
				(three[i % 3] as Array).append(all[i])
			piles[seat] = three
			continue
		var one: Variant = _pick_many(ex, engine, entry, int(seat), "pile1_%d" % int(seat), "What goes into your first pile? One of three is sacrificed at random", all, all.size())
		if one == null:
			return
		var left := all.filter(func(o: GameObject) -> bool: return not (one as Array).has(o))
		var two: Variant = _pick_many(ex, engine, entry, int(seat), "pile2_%d" % int(seat), "What goes into your second pile? The rest is the third", left, left.size())
		if two == null:
			return
		piles[seat] = [one, two, left.filter(func(o: GameObject) -> bool: return not (two as Array).has(o))]
	for seat in piles:
		var lot: Array = (piles[seat] as Array)[st.rng.randi_range(0, 2)]
		_tell(engine, int(seat), "%s sacrifices %s." % [st.players[int(seat)].name, _named(ex, engine, lot)])
		for o in lot:
			if engine.can_be_sacrificed(o):
				st.zones.sacrifice((o as GameObject).object_id)


## "That player or that planeswalker's controller may choose a creature they control and have ~ deal that damage to it instead."
static func _deflected(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var i := int(p["target"])
	var n := ex._value(engine, entry, source, p["n"])
	var id := int(entry.targets[i]) if i < entry.targets.size() else 0
	var seat := TargetingManager.decode_player(id)
	if seat < 0:
		var walker: GameObject = engine.state.objects.get(id)
		if walker == null or walker.zone != BF:
			return
		seat = walker.controller_id
	if n <= 0:
		return
	var herd := _creatures(engine, seat)
	var ans := ex._ask(engine, entry, seat, "deflect", "Have the %d damage dealt to one of your creatures instead?" % n, _options_of(ex, engine, herd), true)
	if ans.s == "paused":
		return
	var takes: GameObject = engine.state.objects.get(int(ans.value)) if ans.s == "picked" else null
	if ans.s == "auto" and (n >= 5 or n >= engine.state.players[seat].life):
		takes = _best(engine, herd, false)
	if takes != null:
		entry.targets[i] = takes.object_id
	_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": n, "target": i})


## Whether a trigger's `only_when` lets it happen for this event (asked by FinchEffects.lets).
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## "if a Giant, Wizard, or spell you controlled dealt damage to it this turn"
	if how.has("hurt_by_yours"):
		var it: GameObject = engine.state.objects.get(int(ctx.get("object_id", 0)))
		if it == null or source == null or int(it.marks.get("damaged_by_turn", -1)) != engine.state.turn_number:
			return false
		var kinds: Array = how["hurt_by_yours"]["subtype_any"]
		return (it.marks.get("hurt_by", []) as Array).any(func(h: Dictionary) -> bool:
			return int(h["by"]) == source.controller_id and (bool(h["spell"]) or bool(h["all"]) or kinds.any(func(k: Variant) -> bool: return (h["kinds"] as Array).has(str(k)))))
	return SwiftEffects.lets(engine, source, how, ctx)


const TYPES := ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"]


static func players(engine: RulesEngine, entry: StackEntry, who: String) -> Variant:
	return SwiftEffects.players(engine, entry, who)


## Amounts RobinWords writes, null for others.
static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		## one number or another ("exile the top two cards. If ~'s additional cost was paid, exile the top three instead")
		"COND_PICK":
			return ex._value(engine, entry, source, d["yes"] if ex._cond_holds(engine, entry, source, d["cond"]) else d["no"])
		"SLOT_PICK":
			var at := _target(engine, entry, d)
			return int(d["yes"]) if at != null and _like(at, source, d["query"]) else int(d["no"])
		## card types of the card discarded for this
		"DISCARD_TYPES":
			var gone: Array = entry.ctx.get("paid_discards", [])
			if gone.is_empty() or not (gone[-1] as GameObject).definition is CardDefinition:
				return 0
			var line := ((gone[-1] as GameObject).definition as CardDefinition).type_line.to_lower()
			return TYPES.filter(func(t: String) -> bool: return line.contains(t)).size()
		## the most a source dealt to a permanent or player at one time this turn
		"BIG_HIT":
			var most := 0
			for e in AbilityExecutor.TurnLog._events(engine, EngineEnums.EventType.DAMAGE):
				most = maxi(most, int((e as GameEvent).payload.get("amount", 0)))
			return most
		"AIMED_POWER":
			var sum := 0
			for t in entry.targets:
				var o: GameObject = engine.state.objects.get(int(t))
				if o != null and o.zone == BF:
					sum += engine.power_of(o)
			return maxi(0, sum)
		## the instants and sorceries you cast before this one this turn
		"SPELLS_BEFORE":
			var n := 0
			for was in engine.state.players[entry.controller_id].spells_cast:
				if (was as GameObject).object_id == int(entry.ctx.get("object_id", 0)):
					break
				n += 1 if _like(was, source, {"type_any": ["instant", "sorcery"]}) else 0
			return n
		## players you declared attackers against this combat (not planeswalkers or battles)
		"SEATS_ATTACKED":
			var seats := {}
			for atk in engine.state.attacks_this_turn:
				if int(atk["controller"]) == entry.controller_id and str(atk["kind"]) == RulesEngine.AttackTargets.PLAYER and engine.state.combat != null \
						and int((atk["obj"] as GameObject).marks.get("attacked_combat", 0)) == engine.state.combat.get_instance_id():
					seats[int(atk["defender"])] = true
			return seats.size()
		"KINDS_ON":
			return source.counters.values().filter(func(c: Variant) -> bool: return int(c) > 0).size() if source != null else 0
		"FOES_STRUCK":
			return engine.state.players.filter(func(pl: PlayerState) -> bool:
				return pl.player_id != entry.controller_id and ((source != null and pl.struck_by_turn.has(source.object_id)) \
					or pl.struck_kinds.values().any(func(k: Variant) -> bool: return (k as Array).has(str(d["subtype"])) or (k as Array).has("*")))).size()
		"MOVED_MINE":
			var came: GameObject = engine.state.objects.get(int(entry.ctx.get("last_moved", 0)))
			return 1 if came != null and came.zone == BF and came.controller_id == entry.controller_id else 0
		## did the creature this is attached to attack or block since your last upkeep?
		"HOST_FOUGHT":
			var body: GameObject = engine.state.objects.get(source.attached_to) if source != null else null
			return 1 if body != null and int(body.marks.get("fought_turn", -1)) >= maxi(0, engine.state.players[entry.controller_id].last_turn_ended) else 0
		## counters on what this trigger is about, as it was
		"HAD_COUNTERS":
			var had: Dictionary = entry.ctx.get("counters", {})
			if d.has("name"):
				return int(had.get(str(d["name"]), 0))
			return had.values().reduce(func(all: int, c: Variant) -> int: return all + int(c), 0)
		"POISONED_FOES":
			return engine.state.players.filter(func(pl: PlayerState) -> bool: return pl.player_id != entry.controller_id and not pl.lost and pl.poison >= int(d["min"])).size()
	return SwiftEffects.value(ex, engine, entry, source, d)
