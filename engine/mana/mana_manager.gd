class_name ManaManager
extends RefCounted

var _state_ref: WeakRef


func bind(state: GameState) -> void:
	_state_ref = weakref(state)


## player -> how much mana they lost as the last step ended ("a player losing unspent mana", MerlinEffects.burnt)
var last_lost: Dictionary = {}


func on_step_end() -> void:
	last_lost = {}
	var gs := _gs()
	if gs == null:
		return
	for p in gs.players:
		if p.mana is ManaPool:
			var mp := p.mana as ManaPool
			## Leyline Tyrant: "You don't lose unspent red mana as steps and phases end." Horizon Stone: "..., that mana becomes colorless instead."
			var rules := _kept_mana(gs, p.player_id)
			var kept := {}
			for letter in FIELD:
				if (rules.keep as Array).has("ALL") or (rules.keep as Array).has(letter):
					kept[FIELD[letter]] = int(mp.get(FIELD[letter]))
			var lost := 0
			for letter in FIELD:
				if not kept.has(FIELD[letter]):
					lost += int(mp.get(FIELD[letter]))
			## "Until end of turn, you don't lose this mana as steps and phases end." (Colossal Plow): what's left of that mana, color
			## by color (the spent part is gone), stays.
			var keep_turn: Dictionary = gs.turn_mana.get(p.player_id, {})
			var stays := {}
			for ck in keep_turn.keys():
				stays[ck] = mini(int(keep_turn[ck]), int(mp.get(ck)))
			gs.turn_mana[p.player_id] = stays
			var from_snow := mp.snowy.duplicate()
			var came := mp.origins.duplicate(true)
			var tied: int = mp.restricted.reduce(func(sum: int, row: Dictionary) -> int: return sum + int(row["n"]), 0)
			mp.empty()
			for field in kept:
				mp.set(field, int(kept[field]))
			for ck2 in stays.keys():
				if not kept.has(ck2):
					mp.set(ck2, int(mp.get(ck2)) + int(stays[ck2]))
					lost -= int(stays[ck2])
			if str(rules.becomes) != "" and lost > 0:
				var into: String = FIELD[rules.becomes]
				mp.set(into, int(mp.get(into)) + lost)
				lost = 0
			last_lost[p.player_id] = lost + tied
			for ck3 in from_snow:
				mp.snowy[ck3] = mini(int(from_snow[ck3]), int(mp.get(ck3)))
			for ck4 in came:
				if int(mp.get(ck4)) > 0:
					mp.origins[ck4] = came[ck4]
	## Firebending (CR 702.189a): its {R} stays until end of combat. Unspent, it comes back after each combat step.
	if gs.step == EngineEnums.Step.END_COMBAT:
		gs.combat_mana.clear()
	else:
		for pid in gs.combat_mana.keys():
			var keep := int(gs.combat_mana[pid])
			var pl := pool(int(pid))
			if pl != null and keep > 0:
				pl.r += keep
				last_lost[int(pid)] = maxi(0, int(last_lost.get(int(pid), 0)) - keep)


const FIELD := {"W": "w", "U": "u", "B": "b", "R": "r", "G": "g", "C": "colorless"}


## Which of a player's unspent mana stays as a step ends ({keep: letters or "ALL"}), and the color the rest becomes instead of being lost.
func _kept_mana(gs: GameState, player_id: int) -> Dictionary:
	var keep: Array = []
	var becomes := ""
	## (until end of turn: not past the cleanup step)
	if gs.step != EngineEnums.Step.CLEANUP:
		for letter in ["W", "U", "B", "R", "G", "ALL"]:
			if int((gs.players[player_id] as PlayerState).turn_facts.get("keep_mana_" + letter, 0)) > 0:
				keep.append(letter)
	var bf: Zone = gs.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD) if gs.zones != null else null
	if bf == null:
		return {"keep": keep, "becomes": becomes}
	for oid in bf.sources():
		var o: GameObject = gs.objects.get(oid)
		if o == null or not (o.definition is CardDefinition):
			continue
		for a in (o.definition as CardDefinition).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.stands(o) or not (ab.static_spec.has("keep_mana") or ab.static_spec.has("lost_mana_becomes")):
				continue
			if o.controller_id != player_id and not bool(ab.static_spec.get("everyone", false)):
				continue
			if ab.static_spec.has("keep_mana"):
				keep.append(str(ab.static_spec["keep_mana"]))
			else:
				becomes = str(ab.static_spec["lost_mana_becomes"])
	return {"keep": keep, "becomes": becomes}


func pool(player_id: int) -> ManaPool:
	var gs := _gs()
	if gs == null or player_id < 0 or player_id >= gs.players.size():
		return null
	var m = gs.players[player_id].mana
	return m if m is ManaPool else null


## `from_snow`: the permanent (or spell) that makes this mana is snow, so it can pay for {S} (CR 107.4h).
## `from`: what made it, {src, kinds} (RulesEngine.mana_maker).
func add(player_id: int, produced: ManaCost, from_snow: bool = false, from: Dictionary = {}) -> void:
	var p := pool(player_id)
	if p != null:
		p.add_cost(produced, from_snow, from)


func pay(player_id: int, cost: ManaCost) -> bool:
	var p := pool(player_id)
	if p == null:
		return cost == null or cost.is_zero()
	return p.pay(cost)


func _gs() -> GameState:
	if _state_ref == null:
		return null
	return _state_ref.get_ref() as GameState
