extends RefCounted
## What can be attacked besides a player: planeswalkers and battles (CR 506.2-506.4, 508.1b, CR 310).
## CombatState.defenders says which player defends against each attacker (the planeswalker's controller, the battle's protector: "defending
## player", CR 508.5); CombatState.attacked says which planeswalker or battle it goes for. An attacker that isn't in `attacked` attacks the
## player. No class_name: use RulesEngine.AttackTargets.

const PLAYER := "PLAYER"
const PLANESWALKER := "PLANESWALKER"
const BATTLE := "BATTLE"


static func is_battle_now(engine: RulesEngine, o: GameObject) -> bool:
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD or o.face_down or not (o.definition is CardDefinition):
		return false
	if engine.layers != null:
		return str(engine.layers.snapshot(engine.state, o, "type").get("type_line", "")).contains("Battle")
	return (o.definition as CardDefinition).type_line.contains("Battle")


## Who protects a battle (CR 310.8): for a Siege an opponent of its controller. With two seats there's only one it can be.
static func protector(engine: RulesEngine, battle: GameObject) -> int:
	var chosen := int(battle.marks.get("protector", -1))
	if chosen >= 0 and chosen != battle.controller_id and chosen < engine.state.players.size() and not engine.state.players[chosen].lost:
		return chosen
	return engine._default_defender(battle.controller_id)


static func kind_of(engine: RulesEngine, o: GameObject) -> String:
	return BATTLE if is_battle_now(engine, o) else (PLANESWALKER if engine.is_planeswalker_now(o) else "")


## The defending player when `o` is attacked, -1 for something that can't be.
static func defended_by(engine: RulesEngine, o: GameObject) -> int:
	match kind_of(engine, o):
		PLANESWALKER:
			return o.controller_id
		BATTLE:
			return protector(engine, o)
	return -1


## The planeswalkers and battles `pid`'s creatures can attack: an opponent's planeswalkers, and battles another player protects.
static func open_to(engine: RulesEngine, pid: int) -> Array:
	var out: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	## ("As long as ~ is attached to a creature, ~ can't be attacked")
	var never: Array = RulesEngine.RuleWords.standing(engine.state, "never_attacked").map(func(p: Array) -> GameObject: return p[0])
	for oid in (bf.object_ids if bf != null else []):
		var o: GameObject = engine.state.objects.get(oid)
		if o == null or o.phased_out or o.face_down or not (o.definition is CardDefinition) or never.has(o):
			continue
		var by := defended_by(engine, o)
		if by >= 0 and by != pid and engine._is_legal_defender(pid, by):
			out.append(int(oid))
	return out


## The planeswalker or battle this creature is attacking, as long as it's still one, still there and still the same player's (CR 506.4c).
static func thing(engine: RulesEngine, attacker_id: int) -> GameObject:
	if not (engine.state.combat is CombatState):
		return null
	var cs := engine.state.combat as CombatState
	var o: GameObject = engine.state.objects.get(int(cs.attacked.get(attacker_id, 0)))
	if o == null or o.phased_out or defended_by(engine, o) != int(cs.defenders.get(attacker_id, -2)):
		return null
	return o


## True when it went for a planeswalker or battle, even one that isn't there any more: it deals no damage to the player then.
static func aimed(engine: RulesEngine, attacker_id: int) -> bool:
	return engine.state.combat is CombatState and int((engine.state.combat as CombatState).attacked.get(attacker_id, 0)) != 0


## The player it's attacking, -1 when it's attacking something else (or nothing).
static func player_of(engine: RulesEngine, attacker_id: int) -> int:
	return -1 if aimed(engine, attacker_id) else engine.defender_of(attacker_id)


## Is this creature attacking `pid` (`wide`: or a planeswalker they control)?
static func attacks(engine: RulesEngine, attacker_id: int, pid: int, wide: bool = false) -> bool:
	if not aimed(engine, attacker_id):
		return engine.defender_of(attacker_id) == pid
	var o := thing(engine, attacker_id)
	return wide and o != null and o.controller_id == pid and engine.is_planeswalker_now(o)


## What the abilities of an attacker are told: the defending player, and what it's attacking.
static func tell(engine: RulesEngine, ctx: Dictionary, attacker_id: int) -> void:
	ctx["defender"] = engine.defender_of(attacker_id)
	var o := thing(engine, attacker_id)
	ctx["attacked_kind"] = kind_of(engine, o) if o != null else ("" if aimed(engine, attacker_id) else PLAYER)
	ctx["attacked_object"] = o.object_id if o != null else 0


## Does a trigger's wish ("a creature attacks you", "... or a planeswalker you control", "~ attacks a battle") fit what is attacked?
##   at_type: PLANESWALKER or BATTLE only; walkers: a planeswalker of that player will do too
static func fits(trigger: Dictionary, kind: String) -> bool:
	if trigger.has("at_type"):
		return str(trigger["at_type"]) == kind
	return kind in ["", PLAYER] or (kind == PLANESWALKER and bool(trigger.get("walkers", false)))


# --- Battles (CR 310) -------------------------------------------------------------------------------------------------------------------

## CR 310.11b: a Siege's own ability, "When the last defense counter is removed from this permanent, exile it, then you may cast it transformed
## without paying its mana cost."; CR 704.5v: a battle with no defense counters whose ability isn't waiting goes to its owner's graveyard.
static func check(engine: RulesEngine) -> void:
	var st := engine.state
	var bf: Zone = st.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	for oid in bf.object_ids.duplicate():
		var o: GameObject = st.objects.get(oid)
		if o == null or not (o.definition is CardDefinition) or not (o.definition as CardDefinition).type_line.contains("Battle"):
			continue
		if int(o.counters.get("defense", 0)) > 0 or not is_battle_now(engine, o):
			continue
		if not o.marks.has("defeated") and (o.definition as CardDefinition).type_line.contains("Siege") \
				and not (engine.layers != null and engine.layers.loses_abilities(st, o)):
			var fx := AbilityEffect.new()
			fx.kind = &"DEFEATED"
			fx.params = {}
			o.marks["defeated"] = engine.put_synthetic(o, o.controller_id, [fx], {"player_id": o.controller_id, "object_id": o.object_id}).stack_id
			continue
		var waiting := int(o.marks.get("defeated", 0))
		if waiting == 0 or not (st.stack as MagicStack).entries.any(func(e: Variant) -> bool: return (e as StackEntry).stack_id == waiting):
			st.zones.move(oid, EngineEnums.ZoneId.GRAVEYARD, o.owner_id)


## (that ability, DEFEATED)
static func defeated(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> void:
	if not entry.ctx.has("siege"):
		var o: GameObject = engine.state.objects.get(entry.source_id)
		if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
			return
		var away: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.EXILE, o.owner_id)
		entry.ctx["siege"] = away.object_id if away != null else 0
	var card: GameObject = engine.state.objects.get(int(entry.ctx["siege"]))
	if card == null or card.zone != EngineEnums.ZoneId.EXILE or not (card.definition is CardDefinition) or (card.definition as CardDefinition).back_face == null:
		return
	var back := (card.definition as CardDefinition).back_face
	var ans := ex._ask_yes_no(engine, entry, entry.controller_id, "siege", "%s is defeated! Cast %s without paying its mana cost?" % [(card.definition as CardDefinition).name, back.name], [card.object_id])
	if ans.s == "paused" or (ans.s == "picked" and not bool(ans.value)):
		return
	if AbilityExecutor.PlayEffects.cast_asking(ex, engine, entry, entry.controller_id, card.object_id, {"mode": "siege"}, true) == "no":
		ex._note(engine, entry.controller_id, "%s can't be cast now." % back.name)
