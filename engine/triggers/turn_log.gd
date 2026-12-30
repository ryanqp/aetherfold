extends RefCounted
## What has happened this turn, counted from the turn's records and the event log since the turn began (GameState.turn_seq).
## Read by TallyWords; the amount is {"expr": "TURN", "of": ..., ...}:
##   DIED       permanents put into a graveyard from the battlefield: `among` a query, `who` YOU / OPPONENT / ANY controlled them, or `owner`
##              true: whose graveyard it was; `other`: not this one
##   EXILED     permanents exiled from the battlefield (`among`, `who`)
##   YARD       cards put into a graveyard (`who` owns it), `from` [zone names], none = anywhere, `not_from`, `among`, `held` (`who` controlled
##              it instead), `tokens` (they count too)
##   LEFT       permanents that left the battlefield (`who` controlled them), `among`; `to` HAND: returned to a hand
##   LEFT_YARD  cards that left a graveyard;  INTO_EXILE cards put into exile (`among`)
##   WARPED     spells cast for their warp cost
##   DAMAGE     damage dealt to players of `who`: `combat` true / false, `by_q` a query for its source, `most`: the most one of them was dealt
##   DEALT      damage this permanent dealt;  COUNTERS_PUT  times counters (`name`, or any) were put on this permanent (`self`) or on
##              permanents `who` controlled;  COUNTERS_BY  times `who` put counters (`name`, or any) on a permanent (`among`: a creature)
##   FACT       a note in PlayerState.turn_facts (`fact`);  ATTACKS  creatures that attacked (`among`);  NTH_CAST  which spell of the turn this was
##   DESCENDED  how many times `who` descended (CR 701.58)
##   DISCARDED / TOKENS / SACRIFICED / LIFE_LOST / LIFE_GAINED / CAST   added up over `who`
##   PLAYERS    how many players of `who` it's true of: `did` LOST_LIFE | DISCARDED | HURT | HURT_IN_COMBAT | DREW (`n` or more) | ATTACKED (now, this
##              combat) | HALF_LIFE | AMOUNT (`amount`, told as that player would, is at least `n`, or at most `most`; `than` more / fewer:
##              than yours is, by at least `by`)
##   MOST_DRAWN the most cards one player of `who` has drawn
##   CAST_MV    mana values of the spells you've cast: `stat` max | sum, `among`, `other`
##   CAST_TYPES card types among them
##   HURT_ME    damage dealt to you;  HURT_SELF  damage dealt to this permanent (`by` YOU: by sources you controlled)
##   RESOLVED   how many times this ability has resolved this turn, this one included
## {"expr": "MAX", "of": [amount, amount]} is the greater of the two.
## No class_name: preload it (TurnLog).

const SeatEffects = preload("res://engine/abilities/seat_effects.gd")


static func _is_who(d: Dictionary, me: int, pid: int) -> bool:
	match str(d.get("who", "YOU")):
		"ANY":
			return true
		"YOU":
			return pid == me
	return pid != me


static func _players(engine: RulesEngine, me: int, d: Dictionary) -> Array:
	return engine.state.players.filter(func(p: PlayerState) -> bool: return _is_who(d, me, p.player_id))


const PERMANENT_TYPES := ["Artifact", "Battle", "Creature", "Enchantment", "Land", "Planeswalker"]


## Did what moved fit `among`? A permanent as it last was, a card as it is printed.
static func _was(pay: Dictionary, among: Dictionary) -> bool:
	if among.is_empty():
		return true
	var def := pay.get("definition") as CardDefinition
	var line := def.type_line if def != null else ""
	if int(pay.get("from_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD:
		line = str(((pay.get("lki", {}) as Dictionary).get("now", {}) as Dictionary).get("type_line", line))
	return _line_is(line, among)


## The words of `among` a type line can answer (TallyWords.LINE_KEYS).
static func _line_is(line: String, among: Dictionary) -> bool:
	for k in among:
		match str(k):
			"type":
				if not line.contains(str(among[k]).capitalize()):
					return false
			"not_type":
				if line.contains(str(among[k]).capitalize()):
					return false
			"type_any":
				if not (among[k] as Array).any(func(t: Variant) -> bool: return line.contains(str(t).capitalize())):
					return false
			"subtype":
				if not Query._subtype_words(line).has(str(among[k])):
					return false
			"subtype_any":
				if not (among[k] as Array).any(func(t: Variant) -> bool: return Query._subtype_words(line).has(str(t))):
					return false
			"permanent":
				if line.contains("Instant") or line.contains("Sorcery"):
					return false
	return true


static func _events(engine: RulesEngine, type: int) -> Array:
	return engine.state.log.since(engine.state.turn_seq).filter(func(e: GameEvent) -> bool: return e.type == type)


static func count(engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> int:
	var st := engine.state
	var me := entry.controller_id
	if me < 0 or me >= st.players.size():
		return 0
	var n := 0
	var among: Dictionary = d.get("among", {})
	match str(d["of"]):
		"DIED":
			for gone in st.deaths_this_turn:
				var ghost: GameObject = gone["obj"]
				var whose: int = ghost.owner_id if bool(d.get("owner", false)) else int(gone["controller"])
				if not _is_who(d, me, whose) or (bool(d.get("other", false)) and source != null and ghost.object_id == source.object_id):
					continue
				## ("Destroy target creature. If another creature died this turn, ...")
				if bool(d.get("not_targets", false)) and entry.targets.has(ghost.object_id):
					continue
				if among.is_empty() or Query._matches(ghost, source if source != null else ghost, among):
					## ("the total power of Daleks that died this turn": as they last were)
					n += maxi(0, int(((engine.as_it_left(ghost.object_id) as Dictionary).get("lki", {}) as Dictionary).get("power", 0))) if str(d.get("stat", "")) == "power" else 1
		"EXILED":
			for e in _events(engine, EngineEnums.EventType.ZONE_CHANGE):
				var ex: Dictionary = (e as GameEvent).payload
				if int(ex.get("from_zone", -1)) != EngineEnums.ZoneId.BATTLEFIELD or int(ex.get("to_zone", -1)) != EngineEnums.ZoneId.EXILE \
						or not _is_who(d, me, int(ex.get("from_controller", -1))):
					continue
				var lki: Dictionary = ex.get("lki", {})
				if str(among.get("type", "")) != "creature" or bool(lki.get("creature", ex.get("definition") is CardDefinition and (ex["definition"] as CardDefinition).is_creature())):
					n += 1
		"YARD", "DESCENDED":
			var from: Array = (d.get("from", []) as Array).map(func(z: Variant) -> int: return int(EngineEnums.ZoneId.get(str(z), -2)))
			for e in _events(engine, EngineEnums.EventType.ZONE_CHANGE):
				var ev := e as GameEvent
				if int(ev.payload.get("to_zone", -1)) != EngineEnums.ZoneId.GRAVEYARD or (bool(ev.payload.get("was_token", false)) and not bool(d.get("tokens", false))) \
						or not _is_who(d, me, int(ev.payload.get("from_controller", -1)) if bool(d.get("held", false)) else ev.player_id):
					continue
				if not from.is_empty() and not from.has(int(ev.payload.get("from_zone", -1))):
					continue
				if d.has("not_from") and int(ev.payload.get("from_zone", -1)) == int(EngineEnums.ZoneId.get(str(d["not_from"]), -2)):
					continue
				if not _was(ev.payload, among):
					continue
				var card: Variant = ev.payload.get("definition")
				if str(d["of"]) == "DESCENDED" and not (card is CardDefinition and (card as CardDefinition).is_permanent_type()):
					continue
				n += 1
		"LEFT", "LEFT_YARD", "INTO_EXILE":
			for e in _events(engine, EngineEnums.EventType.ZONE_CHANGE):
				var mv_ev := e as GameEvent
				var pay: Dictionary = mv_ev.payload
				var hit_zone := false
				var by_whom := mv_ev.player_id
				match str(d["of"]):
					"LEFT":
						hit_zone = int(pay.get("from_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD and int(pay.get("to_zone", -1)) != EngineEnums.ZoneId.BATTLEFIELD \
							and (not d.has("to") or int(pay.get("to_zone", -1)) == int(EngineEnums.ZoneId.get(str(d.get("to", "")), -2)))
						if not d.has("to"):
							by_whom = int(pay.get("from_controller", -1))
					"LEFT_YARD":
						hit_zone = int(pay.get("from_zone", -1)) == EngineEnums.ZoneId.GRAVEYARD and int(pay.get("to_zone", -1)) != EngineEnums.ZoneId.GRAVEYARD
					"INTO_EXILE":
						hit_zone = int(pay.get("to_zone", -1)) == EngineEnums.ZoneId.EXILE and int(pay.get("from_zone", -1)) != EngineEnums.ZoneId.EXILE and not bool(pay.get("was_token", false))
				if hit_zone and _is_who(d, me, by_whom) and _was(pay, among):
					n += 1
		"WARPED":
			for p in _players(engine, me, d):
				n += (p as PlayerState).spells_cast.filter(func(cast: GameObject) -> bool: return cast.cast_mode == "warp").size()
		"DAMAGE":
			var per_player := {}
			for e in _events(engine, EngineEnums.EventType.DAMAGE):
				var dmg := e as GameEvent
				var to := int(dmg.payload.get("to_player", -1))
				if to < 0 or not _is_who(d, me, to) or (d.has("combat") and bool(dmg.payload.get("combat", false)) != bool(d["combat"])):
					continue
				if d.has("by_q"):
					var hitter := dmg.payload.get("by") as GameObject
					if hitter == null or not Query._matches(hitter, source if source != null else hitter, d["by_q"]):
						continue
				per_player[to] = int(per_player.get(to, 0)) + int(dmg.payload.get("amount", 0))
			for to_pid in per_player:
				n = maxi(n, int(per_player[to_pid])) if bool(d.get("most", false)) else n + int(per_player[to_pid])
		## how many different sources of theirs dealt damage
		"HITTERS":
			var hit_by := {}
			for e in _events(engine, EngineEnums.EventType.DAMAGE):
				if (e as GameEvent).payload.get("by") is GameObject and _is_who(d, me, ((e as GameEvent).payload["by"] as GameObject).controller_id):
					hit_by[((e as GameEvent).payload["by"] as GameObject).object_id] = true
			n = hit_by.size()
		"DEALT":
			for e in _events(engine, EngineEnums.EventType.DAMAGE):
				var dealt: Dictionary = (e as GameEvent).payload
				## ("if ~ dealt damage to an opponent this turn")
				if str(d.get("to", "")) == "OPPONENT" and int(dealt.get("to_player", me)) == me:
					continue
				if source != null and int(dealt.get("object_id", 0)) == source.object_id:
					n += int(dealt.get("amount", 0))
		"COUNTERS_PUT":
			for put in st.counters_this_turn:
				if d.has("name") and str(put["name"]) != str(d["name"]):
					continue
				if (source != null and int(put["obj"]) == source.object_id) if bool(d.get("self", false)) else _is_who(d, me, int(put["controller"])):
					n += 1
		"COUNTERS_BY":
			for laid in st.counters_this_turn:
				if (not d.has("name") or str(laid["name"]) == str(d["name"])) and _is_who(d, me, int(laid.get("by", -1))) and (among.is_empty() or bool(laid.get("on", false))):
					n += 1
		"ATTACKS":
			for atk in st.attacks_this_turn:
				if _is_who(d, me, int(atk["controller"])) and (among.is_empty() or Query._matches(atk["obj"], source if source != null else atk["obj"], among)):
					n += 1
		## which spell of its caster's this turn it was
		"NTH_CAST":
			for p in st.players:
				for i in (p as PlayerState).spells_cast.size():
					var cast_id := ((p as PlayerState).spells_cast[i] as GameObject).object_id
					if source != null and cast_id in [source.object_id, source.linked_from]:
						n = i + 1
		"FACT":
			for p in _players(engine, me, d):
				n += int((p as PlayerState).turn_facts.get(str(d["fact"]), 0))
		"DISCARDED", "TOKENS":
			for p in _players(engine, me, d):
				n += int((p as PlayerState).turn_facts.get(str(d["of"]).to_lower(), 0))
		"SACRIFICED":
			var sac_types := {}
			for p in _players(engine, me, d):
				for sac_line in (p as PlayerState).sacrificed_this_turn:
					if not _line_is(str(sac_line), among):
						continue
					n += 1
					for tw in PERMANENT_TYPES:
						if str(sac_line).contains(tw):
							sac_types[tw] = true
			if bool(d.get("types", false)):
				n = sac_types.size()
		"LIFE_LOST":
			for p in _players(engine, me, d):
				n += (p as PlayerState).life_lost_this_turn
		"LIFE_GAINED":
			for p in _players(engine, me, d):
				n += (p as PlayerState).life_gained_this_turn
		"CAST":
			for p in _players(engine, me, d):
				n += (p as PlayerState).spells_this_turn.size()
		"PLAYERS" when str(d["did"]) == "AMOUNT":
			var mine := engine.executor._value(engine, entry, source, d["amount"]) if d.has("than") else 0
			for p in _players(engine, me, d):
				var theirs := SeatEffects.amount(engine.executor, engine, entry, source, d["amount"], (p as PlayerState).player_id)
				if (p as PlayerState).lost:
					continue
				if d.has("most"):
					n += 1 if theirs <= int(d["most"]) else 0
					continue
				## ("each opponent whose life total is less than half their starting life total")
				if d.has("under_half"):
					n += 1 if theirs * 2 < int(d["under_half"] if int(d["under_half"]) > 0 else (st.rules.starting_life if st.rules != null else 40)) else 0
					continue
				var gap := int(d.get("by", 1))
				n += 1 if (theirs >= int(d.get("n", 1)) if not d.has("than") else (theirs >= mine + gap if str(d["than"]) == "more" else theirs <= mine - gap)) else 0
		"PLAYERS":
			for p in _players(engine, me, d):
				n += 1 if _did(engine, p, d) else 0
		"MOST_DRAWN":
			for p in _players(engine, me, d):
				n = maxi(n, (p as PlayerState).draws_this_turn)
		"CAST_MV", "CAST_TYPES":
			var types := {}
			for p in _players(engine, me, d):
				for spell in (p as PlayerState).spells_cast:
					var so := spell as GameObject
					if so == null or not (so.definition is CardDefinition):
						continue
					var sd := so.definition as CardDefinition
					if bool(d.get("other", false)) and source != null and (so.object_id == source.object_id or source.linked_from == so.object_id):
						continue
					if not (d.get("types", []) as Array).is_empty() and not (d["types"] as Array).any(func(t: Variant) -> bool: return sd.type_line.contains(str(t))):
						continue
					for t in ["Artifact", "Battle", "Creature", "Enchantment", "Instant", "Kindred", "Land", "Planeswalker", "Sorcery"]:
						if sd.type_line.contains(str(t)):
							types[t] = true
					var mv := RulesEngine.mana_value(so)
					n = maxi(n, mv) if str(d.get("stat", "sum")) == "max" else n + mv
			if str(d["of"]) == "CAST_TYPES":
				n = types.size()
		"HURT_ME":
			n = st.players[me].damage_this_turn
		"HURT_SELF":
			for e in _events(engine, EngineEnums.EventType.DAMAGE):
				var hit := e as GameEvent
				if source != null and int(hit.payload.get("to_object", 0)) in [source.object_id, source.linked_from, entry.source_id] and int(hit.payload.get("to_object", 0)) != 0 \
						and (str(d.get("by", "")) != "YOU" or hit.player_id == me):
					n += int(hit.payload.get("amount", 0))
		"RESOLVED":
			n = int(entry.ctx.get("nth_resolve", 1))
	return n


static func _did(engine: RulesEngine, p: PlayerState, d: Dictionary) -> bool:
	match str(d["did"]):
		"LOST_LIFE":
			return p.life_lost_this_turn > 0
		"DISCARDED":
			return int(p.turn_facts.get("discarded", 0)) > 0
		"DREW":
			return p.draws_this_turn >= int(d.get("n", 1))
		## ("each opponent who had two or more lands enter the battlefield under their control this turn")
		"LANDED":
			return _events(engine, EngineEnums.EventType.ZONE_CHANGE).filter(func(e: GameEvent) -> bool:
				return int(e.payload.get("to_zone", -1)) == EngineEnums.ZoneId.BATTLEFIELD and e.player_id == p.player_id and e.payload.get("definition") is CardDefinition \
					and (e.payload["definition"] as CardDefinition).is_land()).size() >= int(d.get("n", 1))
		"HURT":
			return p.damage_this_turn > 0 or p.damaged_this_turn
		"HURT_IN_COMBAT":
			return _events(engine, EngineEnums.EventType.DAMAGE).any(func(e: GameEvent) -> bool:
				return bool(e.payload.get("combat", false)) and int(e.payload.get("to_player", -1)) == p.player_id and int(e.payload.get("amount", 0)) > 0)
		"ATTACKED":
			var cs: CombatState = engine.state.combat
			return cs != null and cs.attacker_ids.any(func(aid: int) -> bool: return int(cs.defenders.get(aid, cs.defending_player_id)) == p.player_id and not cs.attacked.has(aid))
		"HALF_LIFE":
			return p.life * 2 <= (int(engine.state.rules.starting_life) if engine.state.rules != null else 40)
	return false
