extends RefCounted
## What each creature may, can't and must do (CR 508.1c-d, 509.1b-c), from the rules in plain words it has as keywords (CombatWords) and the
## ones printed on it. RulesEngine asks as attackers and blockers are declared; the bot's choices go through the same questions.
## No class_name: preload it (CombatRules).

const CombatWords = preload("res://engine/cards/combat_words.gd")


## Every rule on `obj` now, parsed.
static func on(engine: RulesEngine, obj: GameObject) -> Array:
	var out: Array = []
	if obj == null or engine.layers == null:
		return out
	var seen := {}
	for kw in engine.layers.snapshot(engine.state, obj, "kw").get("keywords", PackedStringArray()):
		var k := str(kw)
		if CombatWords.is_rule(k):
			var said := CombatWords.settle(k, obj.controller_id)
			var rule := CombatWords.parse(said)
			if not rule.is_empty() and (not seen.has(said) or rule.has("more_blocks")):
				out.append(rule)
			seen[said] = true
	if obj.definition is CardDefinition and not obj.face_down and not engine.layers.loses_abilities(engine.state, obj):
		for p in CombatWords.printed(obj.definition as CardDefinition):
			var own := CombatWords.settle(str(p), obj.controller_id, obj)
			if not seen.has(own):
				seen[own] = true
				out.append(CombatWords.parse(own))
	return out


static func has(engine: RulesEngine, obj: GameObject, key: String) -> bool:
	return on(engine, obj).any(func(r: Dictionary) -> bool: return r.has(key))


## May `blocker` block `attacker`, as far as these rules go?
static func block_ok(engine: RulesEngine, attacker: GameObject, attacker_rules: Array, blocker: GameObject, blocker_rules: Array) -> bool:
	for a in attacker_rules:
		if a.has("no_block") or (a.has("not_by") and Query._matches(blocker, attacker, a["not_by"])) or (a.has("only_by") and not Query._matches(blocker, attacker, a["only_by"])) \
				or (a.has("not_by_stronger") and engine.power_of(blocker) > engine.power_of(attacker)):
			return false
	for b in blocker_rules:
		if (b.has("wont_block") and Query._matches(attacker, blocker, b["wont_block"])) or (b.has("only_blocks") and not Query._matches(attacker, blocker, b["only_blocks"])):
			return false
	return true


## May `obj` attack player `pid`?
static func may_attack(engine: RulesEngine, obj: GameObject, pid: int) -> bool:
	for r in on(engine, obj):
		if r.has("no_attack") or int(r.get("no_attack_seat", -1)) == pid or (r.has("no_attack_owner") and obj.owner_id == pid):
			return false
	return true


static func may_attack_someone(engine: RulesEngine, obj: GameObject) -> bool:
	for p in engine.state.players:
		if p.player_id != obj.controller_id and not p.lost and may_attack(engine, obj, p.player_id):
			return true
	return false


## What it costs `obj` to attack player `seat`, to block `other`, or to be blocked by it (`what`: attack, block, blocked): {mana, life}, {} for
## nothing (CR 508.1h, 509.1f). `once`: leave out what is paid for blocking at all.
static func toll(engine: RulesEngine, obj: GameObject, what: String, seat: int, other: GameObject = null, once: bool = false) -> Dictionary:
	var mana := ""
	var life := 0
	for r in on(engine, obj):
		var t: Dictionary = r.get("toll", {})
		if t.is_empty() or str(t["on"]) != what or (int(t["seat"]) >= 0 and int(t["seat"]) != seat):
			continue
		if (t["query"] as Dictionary).is_empty():
			if once:
				continue
		elif other == null or not Query._matches(other, obj, t["query"]):
			continue
		var times := 1
		if str(t["per"]) != "":
			times = 0
			for c in obj.counters:
				if str(t["per"]) in ["*", str(c)]:
					times += int(obj.counters[c])
		mana += str(t["mana"]).repeat(times)
		life += int(t["life"]) * times
	mana = mana.replace("{0}", "")
	return {} if mana == "" and life == 0 else {"mana": mana, "life": life}


## Whether `obj` lacks the others it needs beside it among `ids` ("can't attack unless a creature with greater power also attacks").
static func lonely(engine: RulesEngine, obj: GameObject, ids: Array, what: String) -> bool:
	for r in on(engine, obj):
		var c: Dictionary = r.get("company", {})
		if c.is_empty() or str(c["on"]) != what:
			continue
		var n := 0
		for id in ids:
			var o: GameObject = engine.state.objects.get(int(id))
			if o == null or o.object_id == obj.object_id or (bool(c["stronger"]) and engine.power_of(o) <= engine.power_of(obj)):
				continue
			if (c["query"] as Dictionary).is_empty() or Query._matches(o, obj, c["query"]):
				n += 1
		if n < int(c["n"]):
			return true
	return false


static func must(engine: RulesEngine, obj: GameObject, what: String) -> bool:
	return on(engine, obj).any(func(r: Dictionary) -> bool: return str(r.get("must", "")) in [what, "attack or block"])


## The player it has to attack if able ("Target creature attacks target opponent this turn if able"), -1 for none in particular.
static func must_seat(engine: RulesEngine, obj: GameObject) -> int:
	for r in on(engine, obj):
		if r.has("at"):
			return int(r["at"])
	return -1


## The fewest creatures that can block it together (1 for no rule), and whether only one can.
static func fewest_blockers(engine: RulesEngine, attacker: GameObject) -> int:
	var need := 1
	for r in on(engine, attacker):
		need = maxi(need, int(r.get("min_blockers", 1)))
		if r.has("all_block"):
			for oid in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var o: GameObject = engine.state.objects.get(oid)
				if o != null and o.controller_id != attacker.controller_id and engine.is_creature_now(o):
					need += 1
			need = maxi(1, need - 1)
	return need


## Who has to block it if able: {} anybody, a query for "must be blocked by an Eldrazi", null for nobody.
static func wanted_blockers(engine: RulesEngine, attacker: GameObject) -> Array:
	var out: Array = []
	for r in on(engine, attacker):
		if r.has("must_be_blocked"):
			out.append(r["must_be_blocked"])
	return out


static func more_blocks(engine: RulesEngine, obj: GameObject) -> int:
	var n := 0
	for r in on(engine, obj):
		n += int(r.get("more_blocks", 0))
	return mini(n, 99)


## "~ can't be the target of white spells or abilities from white sources.": may `src` (a spell, or the source of an ability) target `obj`?
static func untargetable(engine: RulesEngine, obj: GameObject, src: GameObject) -> bool:
	if src == null:
		return false
	var ability := src.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.GRAVEYARD]
	for r in on(engine, obj):
		for part in r.get("no_target", []):
			if bool(part["abilities"]) == ability and (not bool(part["opp"]) or src.controller_id != obj.controller_id) \
					and ((part["query"] as Dictionary).is_empty() or Query._matches(src, obj, part["query"])):
				return true
	return false


## The attackers a declaration is left with once "can't attack alone" and "can only attack alone" are heeded, for a seat no person plays.
static func settled_attackers(engine: RulesEngine, ids: Array) -> Array:
	var out := ids.duplicate()
	if out.size() > 1:
		for id in ids:
			if out.size() > 1 and has(engine, engine.state.objects.get(int(id)), "lone_attacker"):
				out.erase(id)
	var again := true
	while again:
		again = false
		for id2 in out.duplicate():
			if lonely(engine, engine.state.objects.get(int(id2)), out, "attack"):
				out.erase(id2)
				again = true
	if out.size() == 1 and has(engine, engine.state.objects.get(int(out[0])), "not_lone_attacker"):
		out.clear()
	return out
