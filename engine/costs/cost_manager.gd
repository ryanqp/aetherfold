class_name CostManager
extends RefCounted

var _state_ref: WeakRef = null
## The player's own picks for costs that choose ("Sacrifice a creature", "Discard a card", "Tap two untapped Elves you control"):
## {str(index of the cost in ability.costs): [object ids]}, set by the engine just before pay() and cleared after. A pick that
## isn't a legal candidate, or the wrong number of them, is ignored and the automatic choice is used instead.
var picks: Dictionary = {}

const CHOOSING_COSTS := [&"SACRIFICE", &"RETURN_OWN", &"TAP_PERMANENTS", &"UNTAP_PERMANENTS", &"DISCARD", &"EXILE_FROM_GRAVEYARD"]
const AbilityCosts = preload("res://engine/costs/ability_costs.gd")
## The number named for a cost that counts ("Sacrifice X lands"), set by the engine just before pay(); -1 for the least that works.
var named: int = -1
## Who pays when it isn't the permanent's controller ("Any player may activate this ability"); -1 otherwise.
var payer: int = -1
## What pay() used last (AbilityCosts.pay): {n, power, toughness, mv, types, exiled, cards}.
var paid: Dictionary = {}


func _pid(obj: GameObject) -> int:
	return payer if payer >= 0 else (obj.controller_id if obj.controller_id >= 0 else obj.owner_id)


func _engine() -> RulesEngine:
	var st := _state()
	return st.engine.get_ref() as RulesEngine if st != null and st.engine != null else null


func bind(state: GameState) -> void:
	_state_ref = weakref(state)


func _state() -> GameState:
	return _state_ref.get_ref() as GameState if _state_ref != null else null

func mana_cost(ability: Ability) -> ManaCost:
	var total := ManaCost.new()
	if ability == null:
		return total
	for c in ability.costs:
		if c is AbilityCost and (c as AbilityCost).kind == &"MANA":
			total.absorb(ManaCost.parse((c as AbilityCost).mana))
	return total


func can_pay(obj: GameObject, ability: Ability) -> bool:
	if obj == null or ability == null:
		return false
	for c in ability.costs:
		if not (c is AbilityCost):
			return false
		var cost := c as AbilityCost
		if cost.kind == &"TAP" and obj.tapped:
			return false
		if cost.kind == &"UNTAP" and not (obj.tapped and _may(&"untap_fn", obj)):
			return false
		if cost.kind in [&"SACRIFICE", &"RETURN_OWN"] and sacrifice_candidates(obj, str(cost.mana), cost.kind == &"SACRIFICE").size() < _spec_count(str(cost.mana)):
			return false
		if cost.kind == &"TAP_PERMANENTS" and _untapped_candidates(obj, str(cost.mana)).size() < _spec_count(str(cost.mana)):
			return false
		if cost.kind == &"UNTAP_PERMANENTS" and _tapped_candidates(obj, str(cost.mana)).size() < _spec_count(str(cost.mana)):
			return false
		if cost.kind == &"EXILE_FROM_GRAVEYARD" and _graveyard_candidates(obj, str(cost.mana)).size() < _spec_count(str(cost.mana)):
			return false
		if cost.kind == &"DISCARD" and _discard_pick(obj, str(cost.mana)) == null:
			return false
		if cost.kind == &"REMOVE_COUNTER" and int(obj.counters.get(_counter_spec(str(cost.mana))[0], 0)) < int(_counter_spec(str(cost.mana))[1]):
			return false
		## Energy (CR 107.14): pay {E} only if you have that much.
		if cost.kind == &"PAY_ENERGY":
			var est := _state()
			if est == null or obj.controller_id < 0 or obj.controller_id >= est.players.size() or est.players[obj.controller_id].energy < int(cost.mana):
				return false
		## CR 606.6: a loyalty cost can't remove more loyalty counters than the planeswalker has.
		if cost.kind == &"LOYALTY" and int(obj.counters.get("loyalty", 0)) + int(cost.mana) < 0:
			return false
		## CR 119.4: a player can pay life only if their life total is at least that much.
		if cost.kind == &"PAY_LIFE":
			var st := _state()
			if st == null or obj.controller_id < 0 or obj.controller_id >= st.players.size() or st.players[_pid(obj)].life < _life_amount(obj, str(cost.mana)):
				return false
	if AbilityCosts.parts_of(ability).is_empty():
		return true
	var eng := _engine()
	if eng == null:
		return false
	var x := named
	if x < 0 and AbilityCosts.counts(ability):
		var open := AbilityCosts.numbers(eng, obj, ability)
		if open.is_empty():
			return false
		x = int(open[open.size() - 1])
	return bool(AbilityCosts.plan(eng, obj, ability, x).ok)


## The costs of `ability` where the player has a real choice to make (more candidates than the cost needs):
## [{index, kind, need, candidates: [object ids], verb}], in the order the costs are paid. Empty when nothing is to choose.
func choices(obj: GameObject, ability: Ability, x: int = 0) -> Array:
	var out: Array = []
	if obj == null or ability == null:
		return out
	if not AbilityCosts.parts_of(ability).is_empty() and _engine() != null:
		out = AbilityCosts.choices(_engine(), obj, ability, x)
	for i in ability.costs.size():
		var cost := ability.costs[i] as AbilityCost
		if cost == null or not (cost.kind in CHOOSING_COSTS):
			continue
		var cands := _candidates_for(obj, cost)
		var need := 1 if cost.kind == &"DISCARD" else _spec_count(str(cost.mana))
		if cands.size() <= need:
			continue
		var ids: Array = []
		for c in cands:
			ids.append((c as GameObject).object_id)
		var verb: String = str({&"SACRIFICE": "sacrifice", &"RETURN_OWN": "return to your hand", &"TAP_PERMANENTS": "tap",
			&"UNTAP_PERMANENTS": "untap", &"DISCARD": "discard", &"EXILE_FROM_GRAVEYARD": "exile"}.get(cost.kind, "use"))
		out.append({"index": i, "kind": str(cost.kind), "need": need, "candidates": ids, "verb": verb})
	return out


func _candidates_for(obj: GameObject, cost: AbilityCost) -> Array:
	match cost.kind:
		&"SACRIFICE", &"RETURN_OWN":
			return sacrifice_candidates(obj, str(cost.mana), cost.kind == &"SACRIFICE")
		&"TAP_PERMANENTS":
			return _untapped_candidates(obj, str(cost.mana))
		&"UNTAP_PERMANENTS":
			return _tapped_candidates(obj, str(cost.mana))
		&"EXILE_FROM_GRAVEYARD":
			return _graveyard_candidates(obj, str(cost.mana))
		&"DISCARD":
			var out: Array = []
			var st := _state()
			if st != null and st.zones != null:
				var hand: Zone = st.zones.get_zone(EngineEnums.ZoneId.HAND, obj.controller_id)
				if hand != null:
					for oid in hand.object_ids:
						var c: GameObject = st.objects.get(oid)
						if c != null and c.definition is CardDefinition and discard_fits(c.definition as CardDefinition, str(cost.mana)):
							out.append(c)
			return out
	return []


## What a choosing cost takes: the player's picks for cost `index` when they are `need` distinct legal candidates, else the
## automatic choice (the first `need` candidates: tokens and cheap permanents first, see sacrifice_candidates).
func _chosen(index: int, candidates: Array, need: int) -> Array:
	var want: Variant = picks.get(str(index), null)
	if want is Array and (want as Array).size() == need:
		var by_id := {}
		for c in candidates:
			by_id[(c as GameObject).object_id] = c
		var got: Array = []
		for w in want:
			var o: Variant = by_id.get(int(w))
			if o == null or got.has(o):
				got = []
				break
			got.append(o)
		if got.size() == need:
			return got
	return candidates.slice(0, mini(need, candidates.size()))


func _tell_counters(obj: GameObject, name: String, n: int) -> void:
	var st := _state()
	var eng: RulesEngine = st.engine.get_ref() as RulesEngine if st != null and st.engine != null else null
	if eng != null:
		RulesEngine.Events.counters_put(eng, obj, name, n, _pid(obj))


func pay(obj: GameObject, ability: Ability) -> bool:
	paid = {}
	if not can_pay(obj, ability):
		return false
	var parts := {}
	if not AbilityCosts.parts_of(ability).is_empty():
		var x := named
		if x < 0 and AbilityCosts.counts(ability):
			x = int(AbilityCosts.numbers(_engine(), obj, ability)[0])
		parts = AbilityCosts.plan(_engine(), obj, ability, x, picks)
		if not bool(parts.ok):
			return false
		named = x
	var info := {"n": 0, "power": 0, "toughness": 0, "mv": 0, "types": [], "exiled": [], "cards": []}
	for ci in ability.costs.size():
		var cost := ability.costs[ci] as AbilityCost
		if cost.kind == &"TAP":
			obj.tapped = true
		elif cost.kind == &"UNTAP":
			obj.tapped = false
		elif cost.kind == &"LOYALTY":
			obj.counters["loyalty"] = int(obj.counters.get("loyalty", 0)) + int(cost.mana)
			_tell_counters(obj, "loyalty", int(cost.mana))
		elif cost.kind == &"PAY_LIFE":
			var st := _state()
			if st != null:
				var pay_n := _life_amount(obj, str(cost.mana))
				st.players[_pid(obj)].life -= pay_n
				st.log.append(EngineEnums.EventType.LIFE_CHANGE, _pid(obj), {to_player = _pid(obj), amount = pay_n})
				var eng: RulesEngine = st.engine.get_ref() as RulesEngine if st.engine != null else null
				if eng != null and pay_n > 0:
					RulesEngine.Events.tell(eng, "EV_PAID_LIFE", {"player": _pid(obj), "n": pay_n})
		elif cost.kind == &"ADD_COUNTER":
			obj.counters[cost.mana] = int(obj.counters.get(cost.mana, 0)) + 1
			_tell_counters(obj, str(cost.mana), 1)
		elif cost.kind == &"REMOVE_COUNTER":
			var rspec := _counter_spec(str(cost.mana))
			obj.counters[rspec[0]] = maxi(0, int(obj.counters.get(rspec[0], 0)) - int(rspec[1]))
		elif cost.kind == &"PAY_ENERGY":
			var est2 := _state()
			if est2 != null:
				est2.players[obj.controller_id].spend_energy(int(cost.mana))
		elif cost.kind == &"DISCARD":
			var dc := _discard_pick(obj, str(cost.mana))
			if picks.has(str(ci)):
				var dpick := _chosen(ci, _candidates_for(obj, cost), 1)
				if not dpick.is_empty():
					dc = dpick[0]
			var st3 := _state()
			## (the ordinary discard: madness and "whenever you discard a card" see it, CR 702.35a)
			var deng: RulesEngine = st3.engine.get_ref() as RulesEngine if st3 != null and st3.engine != null else null
			if dc != null and deng != null:
				info.n = 1
				AbilityCosts._note(deng, info, dc.object_id)
				var thrown := deng.discard_card(dc.owner_id, dc.object_id)
				if thrown != null:
					(info.cards as Array).append(thrown.object_id)
			elif dc != null and st3 != null:
				dc.discarded_turn = st3.turn_number
				st3.zones.move(dc.object_id, EngineEnums.ZoneId.GRAVEYARD, dc.owner_id)
		elif cost.kind in [&"SACRIFICE", &"RETURN_OWN"]:
			var pick := _chosen(ci, sacrifice_candidates(obj, str(cost.mana), cost.kind == &"SACRIFICE"), _spec_count(str(cost.mana)))
			var st2 := _state()
			for k in pick.size():
				if st2 == null:
					break
				var victim: GameObject = pick[k]
				## "X is the sacrificed creature's power" (Ghoulcaller Gisa): remembered for the ability that is being paid for.
				if victim.definition is CardDefinition:
					var seng: RulesEngine = st2.engine.get_ref() as RulesEngine if st2.engine != null else null
					obj.marks["sac_power"] = int(obj.marks.get("sac_power", 0)) + (seng.power_of(victim) if seng != null else 0)
					obj.marks["sac_toughness"] = int(obj.marks.get("sac_toughness", 0)) + (seng.toughness_of(victim) if seng != null else 0)
					obj.marks["sac_mv"] = int(obj.marks.get("sac_mv", 0)) + (victim.definition as CardDefinition).cmc
				if cost.kind == &"SACRIFICE":
					obj.marks["sac_id"] = victim.object_id
					victim.marks["sacrificed"] = true  ## read by "Whenever you sacrifice a ..." (see TriggerManager)
				st2.zones.move(victim.object_id, EngineEnums.ZoneId.HAND if cost.kind == &"RETURN_OWN" else EngineEnums.ZoneId.GRAVEYARD, victim.owner_id)
		elif cost.kind == &"EXILE_FROM_GRAVEYARD":
			var st4 := _state()
			for xc in _chosen(ci, _graveyard_candidates(obj, str(cost.mana)), _spec_count(str(cost.mana))):
				if st4 != null:
					var gone: GameObject = st4.zones.move((xc as GameObject).object_id, EngineEnums.ZoneId.EXILE, (xc as GameObject).owner_id)
					if gone != null:
						(obj.marks.get_or_add("paid_exiles", []) as Array).append(gone.object_id)
		elif cost.kind == &"UNTAP_PERMANENTS":
			for u in _chosen(ci, _tapped_candidates(obj, str(cost.mana)), _spec_count(str(cost.mana))):
				(u as GameObject).tapped = false
		elif cost.kind == &"TAP_PERMANENTS":
			for t in _chosen(ci, _untapped_candidates(obj, str(cost.mana)), _spec_count(str(cost.mana))):
				(t as GameObject).tapped = true
	if not parts.is_empty():
		info = AbilityCosts.pay(_engine(), obj, ability, named, parts.uses)
	paid = info if not parts.is_empty() or int(info.n) > 0 else {}
	return true


## N of a "Waterbend {N}" cost (CR 701.67), 0 when the ability has none.
func waterbend_amount(ability: Ability) -> int:
	if ability == null:
		return 0
	var n := 0
	for c in ability.costs:
		if c is AbilityCost and (c as AbilityCost).kind == &"MANA" and (c as AbilityCost).from == &"WATERBEND":
			n += ManaCost.parse((c as AbilityCost).mana).generic
	return n


## "Sacrifice a creature" / "Sacrifice another artifact or creature" / "Sacrifice a Frog" as an ability cost. `spec` is
## "<a|another>|<type words joined with ' or '>". Candidates are the controller's matching permanents, cheapest first
## (tokens, then low mana value, then low power), which is what is sacrificed. `sacrificing` false: for a cost that only returns, taps or
## untaps them.
func sacrifice_candidates(obj: GameObject, spec: String, sacrificing: bool = true) -> Array:
	var st := _state()
	var out: Array = []
	if st == null or obj == null or st.zones == null:
		return out
	var parts := spec.split("|")
	var other := parts.size() > 1 and parts[0] == "another"
	var words := (parts[parts.size() - 1] as String).to_lower().split(" or ", false)
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return out
	## "black creature", "Zombie", "artifact or creature": the grammar's group query when it understands the phrase.
	var gq := OracleIr.new()._group_query(" ".join(PackedStringArray(parts.slice(parts.size() - 1))))
	for oid in bf.object_ids:
		var o: GameObject = st.objects.get(oid)
		if o == null or o.controller_id != obj.controller_id or not (o.definition is CardDefinition):
			continue
		if other and o.object_id == obj.object_id:
			continue
		if sacrificing and not _may(&"sacrifice_fn", o):
			continue
		var tl := (o.definition as CardDefinition).type_line
		var hit := false
		if not gq.is_empty() and not (parts[parts.size() - 1] as String).contains(" or "):
			if Query._matches(o, obj, gq):
				out.append(o)
			continue
		for w in words:
			var word := str(w).strip_edges()
			if word == "permanent" or tl.to_lower().contains(word) or Query._subtype_words(tl).has(word.capitalize()):
				hit = true
		if hit:
			out.append(o)
	out.sort_custom(func(a: GameObject, b: GameObject) -> bool:
		if a.is_token != b.is_token:
			return a.is_token
		var ca := (a.definition as CardDefinition).cmc
		var cb := (b.definition as CardDefinition).cmc
		return ca < cb)
	return out


## The card thrown away for a "Discard a card" cost: an extra land first, otherwise the cheapest card in hand.
## "Discard a creature card: ..." (Vampire Hounds): a DISCARD cost's `mana` names the card type it needs ("" = any card,
## "nonland" = not a land).
static func discard_fits(d: CardDefinition, filter: String) -> bool:
	if d == null:
		return false
	if filter == "":
		return true
	if filter == "nonland":
		return not d.is_land()
	return d.type_line.to_lower().contains(filter)


func _discard_pick(obj: GameObject, filter: String = "") -> GameObject:
	var st := _state()
	if st == null or st.zones == null or obj == null:
		return null
	var hand: Zone = st.zones.get_zone(EngineEnums.ZoneId.HAND, obj.controller_id)
	if hand == null:
		return null
	var best: GameObject = null
	var best_v := 1000000
	for oid in hand.object_ids:
		var c: GameObject = st.objects.get(oid)
		if c == null or not (c.definition is CardDefinition) or not discard_fits(c.definition as CardDefinition, filter):
			continue
		var d := c.definition as CardDefinition
		var v := (-1 if d.is_land() else 0) + d.cmc * 2
		if v < best_v:
			best_v = v
			best = c
	return best


## Life paid for a PAY_LIFE cost: a number, or "ID_COLORS" = the number of colors in your commanders' color identity (War Room).
func _life_amount(obj: GameObject, spec: String) -> int:
	if spec != "ID_COLORS":
		return int(spec)
	var st := _state()
	if st == null or obj.controller_id < 0 or obj.controller_id >= st.players.size():
		return 0
	var colors := {}
	for cid in st.players[obj.controller_id].commander_ids:
		var c: GameObject = st.objects.get(int(cid))
		if c != null and c.definition is CardDefinition:
			for col in (c.definition as CardDefinition).color_identity:
				colors[str(col)] = true
	return colors.size()


## "<a|another>|<N>|<what>" (or the older "<a|another>|<what>"): how many a cost needs.
func _spec_count(spec: String) -> int:
	var parts := spec.split("|")
	return maxi(1, int(parts[1])) if parts.size() == 3 and (parts[1] as String).is_valid_int() else 1


## "Tap two untapped artifacts you control": matching untapped permanents, cheapest first (the source may tap itself).
func _untapped_candidates(obj: GameObject, spec: String) -> Array:
	var out: Array = []
	for c in sacrifice_candidates(obj, spec):
		if not (c as GameObject).tapped:
			out.append(c)
	return out


## "Exile two creature cards from your graveyard": matching cards there, cheapest first ("another" / "other": not the card itself).
func _graveyard_candidates(obj: GameObject, spec: String) -> Array:
	var out: Array = []
	var st := _state()
	if st == null or st.zones == null or obj == null:
		return out
	var parts := spec.split("|")
	var what := parts[2] if parts.size() == 3 else ""
	var q := OracleIr.new()._general_query("target " + what) if what != "" else {}
	var gy: Zone = st.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, obj.controller_id)
	if gy == null or (what != "" and q.is_empty()):
		return out
	for oid in gy.object_ids:
		var c: GameObject = st.objects.get(oid)
		if c == null or not (c.definition is CardDefinition) or (parts[0] == "another" and c.object_id == obj.object_id):
			continue
		if q.is_empty() or Query._matches(c, obj, q):
			out.append(c)
	out.sort_custom(func(a: GameObject, b: GameObject) -> bool: return (a.definition as CardDefinition).cmc < (b.definition as CardDefinition).cmc)
	return out


## "Untap a tapped creature you control": matching tapped permanents.
func _tapped_candidates(obj: GameObject, spec: String) -> Array:
	var out: Array = []
	for c in sacrifice_candidates(obj, spec, false):
		if (c as GameObject).tapped and _may(&"untap_fn", c):
			out.append(c)
	return out


## What the engine says of a permanent (ZoneManager.sacrifice_fn, untap_fn); yes when nobody is asked.
func _may(asked: StringName, obj: GameObject) -> bool:
	var st := _state()
	if st == null or st.zones == null:
		return true
	var fn: Callable = st.zones.get(asked)
	return not fn.is_valid() or bool(fn.call(obj))


## A REMOVE_COUNTER cost's text: "spore" (one counter) or "spore|3" (three): [name, count].
static func _counter_spec(text: String) -> Array:
	var parts := text.split("|")
	return [parts[0], int(parts[1]) if parts.size() > 1 else 1]
