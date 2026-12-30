class_name KeywordRules
extends RefCounted

## Keyword abilities that change how a card is cast or used: kicker, flashback, escape, retrace, dash, prowl,
## emerge, morph, madness, miracle, suspend, rebound, convoke, delve, cycling, ninjutsu, crew, ward, phasing.
## Card data comes from CardDefinition.kw() (see KeywordLines). Everything here runs inside RulesEngine.

const CastCosts = preload("res://engine/costs/cast_costs.gd")
const Events = preload("res://engine/triggers/events.gd")
const LentKeywords = preload("res://engine/keywords/lent_keywords.gd")
const PlayEffects = preload("res://engine/abilities/play_effects.gd")
const Lasting = preload("res://engine/layers/lasting.gd")
const Rooms = preload("res://engine/keywords/rooms.gd")
const OwnCasts = preload("res://engine/costs/own_casts.gd")
const Fair = preload("res://engine/keywords/fair.gd")
const CREATURE_SLOT := {"id": 0, "kind": "PERMANENT", "count": 1, "query": {"type": "creature"}}

## The engine owns this object, so it holds the engine only weakly: a strong link back made a reference cycle that kept every
## finished game's objects alive (AUDIT-027).
var _engine_ref: WeakRef
var engine: RulesEngine:
	get:
		return _engine_ref.get_ref() as RulesEngine if _engine_ref != null else null
	set(value):
		_engine_ref = weakref(value) if value != null else null


func _init(p_engine: RulesEngine = null) -> void:
	engine = p_engine


# --- Helpers --------------------------------------------------------------------------------

func _def(obj: GameObject) -> CardDefinition:
	return obj.definition as CardDefinition if obj != null and obj.definition is CardDefinition else null


func kw_of(obj: GameObject) -> Dictionary:
	var d := _def(obj)
	var out: Dictionary = d.kw() if d != null else {}
	## ("Cards in graveyards lose all abilities.": only what something else gives them is left)
	if obj != null and obj.zone == EngineEnums.ZoneId.GRAVEYARD and engine != null and engine.layers != null and engine.layers.yards_mute(engine.state) >= 0:
		out = {}
	## Keyword abilities an effect gives it ("is a Vehicle artifact with crew 5", Swift Reconfiguration).
	if obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD and engine != null and engine.layers != null:
		var specs: Array = engine.layers.attached_specs(engine.state, obj, "grant_kw")
		if not specs.is_empty():
			out = out.duplicate()
			for sp in specs:
				var g: Dictionary = (sp as Dictionary)["grant_kw"]
				for k in g.keys():
					## (it still has its own too: the cheaper crew cost is the one to use, and each absorb counts, CR 702.64c)
					if str(k) == "crew" and out.has("crew"):
						out[k] = mini(int(out[k]), int(g[k]))
					elif str(k) == "absorb":
						out[k] = int(out.get(k, 0)) + int(g[k])
					else:
						out[k] = g[k]
		## ("it gains crew 2" until end of turn)
		var lent: Array = obj.marks.get("lent_crew", [])
		if not lent.is_empty() and int(lent[0]) == engine.state.turn_number:
			out = out.duplicate()
			out["crew"] = mini(int(out.get("crew", lent[1])), int(lent[1]))
		var taken: Dictionary = engine.layers.borrowed_keywords(engine.state, obj)
		if not taken.is_empty():
			out = out.duplicate()
			out.merge(taken)
	## "Creature spells you cast have convoke", "Each creature card in your graveyard has unearth {2}{B}": what other cards give it.
	if obj != null and obj.zone != EngineEnums.ZoneId.BATTLEFIELD and engine != null and engine.state != null and engine.state.zones != null:
		out = LentKeywords.add_to(engine, obj, out)
	return out


func _cost(text: String) -> ManaCost:
	return ManaCost.parse(text)


## The mana of a keyword's cost with what changes it ("Cycling abilities you activate cost {2} less to activate", "Flashback costs you
## pay cost {2} less").
func _kcost(pid: int, obj: GameObject, key: String, text: String) -> ManaCost:
	return engine.changed_ability_cost(pid, obj, key, ManaCost.parse(text))


func _zone_ids(zone_id: int, pid: int) -> Array:
	var z: Zone = engine.state.zones.get_zone(zone_id, pid)
	return z.object_ids.duplicate() if z != null else []


func _obj(oid: int) -> GameObject:
	return engine.state.objects.get(oid)


func _is_creature(obj: GameObject) -> bool:
	return engine.is_creature_now(obj)


# --- Casting: costs and modes -----------------------------------------------------------------

## Works out what it takes to cast `obj` with `extra` ({mode, kicks, kick_idx, sac_id, discard_id}).
## Returns {ok, error, cost (hybrid not yet resolved), mode, kicks, exile_ids, sac_id, discard_id, face_down}.
func plan(pid: int, obj: GameObject, extra: Dictionary) -> Dictionary:
	engine._afford_extra = extra
	## (a modal double-faced card cast as its back face: everything goes by that face)
	if engine.show_as(obj, extra):
		var turned := _plan_face(pid, obj, extra)
		engine.show_front(obj)
		return turned
	return _plan_face(pid, obj, extra)


## Casting the other half of a card: an adventure, an omen or the right half of a split card, or a right half with aftermath.
const HALF_MODES := ["adventure", "half", "aftermath"]


## The ways of casting a card for the mana cost printed on it (with or without something more).
const PRINTED_COST := ["", "flash_if", "flash_paid", "retrace", "jump_start", "graveyard_perm", "offering", "adventure", "half", "aftermath", "fuse"]


## A card with no mana cost at all: that's a cost that can't be paid (CR 118.6, 202.1b), unlike {0}.
static func unpriced(d: CardDefinition) -> bool:
	return d != null and d.mana_cost.strip_edges() == "" and int(d.cmc) == 0 and not d.is_land()


## The mode the other half of this card is cast in, "" when it has none.
static func half_mode(d: CardDefinition) -> String:
	if d == null or d.other_half == null:
		return ""
	if d.other_half.oracle_text.to_lower().contains("aftermath"):
		return "aftermath"
	return "adventure" if d.other_half.type_line.contains("Adventure") else "half"


## Which side of the card a cast is: "back" (a modal double-faced card's), "half" (the other half), "" (the front, or the left half).
static func side_of(extra: Dictionary) -> String:
	if str(extra.get("mode", "")) in HALF_MODES:
		return "half"
	return str(extra.get("face", ""))


## The face whose text the spell has when it isn't the one the card shows in its zone: disturb casts the back (CR 702.146a).
static func cast_face(def: CardDefinition, mode: String) -> CardDefinition:
	if def != null and mode == "disturb" and def.back_face != null:
		return def.back_face
	return def


## The spell abilities added to a spell as it's cast, in order: the other half of a fused one, and the cards spliced onto it.
func _added_parts(def: CardDefinition, pl: Dictionary) -> Array:
	var out: Array = []
	if str(pl.get("mode", "")) == "fuse" and def != null and def.other_half != null:
		out.append(def.other_half.spell_ability())
	for sid in pl.get("splice", []):
		var sd := _def(_obj(int(sid)))
		if sd != null:
			out.append(sd.spell_ability())
	return out.filter(func(a: Variant) -> bool: return a is Ability)


## All the target slots of the spell being cast: its own, then those of the parts added to it (CR 702.47b, 702.102d).
func cast_slots(def: CardDefinition, pl: Dictionary) -> Array:
	## (cast face down it's a 2/2 creature spell with no text: an Aura doesn't target anything then, CR 708.4)
	if bool(pl.get("face_down", false)):
		return []
	var own: Ability = def.spell_ability() if def != null else null
	var out: Array = own.targets.duplicate() if own != null else []
	for part in _added_parts(def, pl):
		var by := out.size()
		if by > 0 and own != null and out.size() == own.targets.size():
			var harms := TargetingManager.effects_hostile(own.effects)
			for i in by:
				out[i] = (out[i] as Dictionary).merged({"harms": TargetingManager.slot_hostile(out[i], harms)})
		var theirs := TargetingManager.effects_hostile((part as Ability).effects)
		for slot in (part as Ability).targets:
			var one: Dictionary = TargetingManager.TargetGroups.behind(slot, by)
			one["id"] = int((slot as Dictionary).get("id", 0)) + by
			one["harms"] = TargetingManager.slot_hostile(slot, theirs)
			one["apart"] = by
			out.append(one)
	return out


const Gannet := preload("res://engine/abilities/gannet_effects.gd")


## The effects of the parts added to the spell, aimed at their own targets.
func added_effects(def: CardDefinition, pl: Dictionary) -> Array:
	var own: Ability = def.spell_ability() if def != null else null
	var by := own.targets.size() if own != null else 0
	var out: Array = []
	var n := 1
	for part in _added_parts(def, pl):
		n += 1
		for fx in (part as Ability).effects:
			var copy := AbilityEffect.new()
			copy.kind = (fx as AbilityEffect).kind
			copy.params = TargetingManager.TargetGroups.behind((fx as AbilityEffect).params, by, "part%d_" % n)
			out.append(copy)
		by += (part as Ability).targets.size()
	return out


func _plan_face(pid: int, obj: GameObject, extra: Dictionary) -> Dictionary:
	var def := _def(obj)
	if obj != null:
		obj.marks.erase("only_from")
		if extra.has("only_from"):
			obj.marks["only_from"] = extra["only_from"]
	var out := {"ok": true, "error": "", "cost": ManaCost.new(), "mode": str(extra.get("mode", "")), "kicks": 0,
		"exile_ids": [], "sac_id": 0, "discard_id": 0, "face_down": false, "life": 0, "from_zone": obj.zone}
	if def == null:
		out.ok = false
		out.error = "no card"
		return out
	var kw := kw_of(obj)
	var mode := str(out.mode)
	if extra.has("own_idx") and not OwnCasts.allows(engine, pid, obj, extra):
		return _fail(out, "its own text doesn't let you cast it from there right now")
	if not extra.has("own_idx") and OwnCasts.only_elsewhere(def):
		return _fail(out, "it can only be cast from where its text says")
	var base: ManaCost = ManaCost.for_card(def.mana_cost, int(def.cmc))
	## "You may play that card this turn, and mana of any type can be spent to cast it.": see PlayEffects.
	var pm := {} if mode in GRAVEYARD_MODES or mode in EXILE_MODES or extra.has("own_idx") else PlayEffects.allowed(engine, pid, obj)
	if not pm.is_empty():
		## "You may cast it from your graveyard as an Adventure": that half only (CR 715.3a)
		if pm.has("as") and mode != str(pm["as"]):
			return _fail(out, "it can only be cast as an Adventure")
		if mode != "" and mode == str(pm.get("not_as", "")):
			return _fail(out, "it's on an adventure: only the creature can be cast now")
		if bool(pm.get("free", false)) and mode != "" and not (mode in HALF_MODES):
			return _fail(out, "it's cast without paying its mana cost, so not for another cost")
		out["permit"] = pm
		base = PlayEffects.price(pm, pid, base)
		if bool(pm.get("bend", false)):
			out["waterbend_x"] = true
		if bool(pm.get("life", false)):
			if mode != "" and not (mode in HALF_MODES):
				return _fail(out, "it's cast by paying life, so not for another cost")
			out.life = int(def.cmc)
			if not engine.state.players[pid].can_pay(int(def.cmc)):
				return _fail(out, "you don't have enough life")
	## (a card with no mana cost needs another way to be cast: suspend, "without paying its mana cost", an alternative cost)
	if mode in PRINTED_COST and not extra.has("own_idx") and unpriced(def) and not (bool(pm.get("free", false)) or bool(pm.get("life", false)) or pm.has("instead")):
		return _fail(out, "it has no mana cost, so it can only be cast some other way")
	match mode:
		"flash_if":
			## "You may cast ~ as though it had flash if X is 3 or less / it's cast using teamwork / it targets a commander."
			var only_if := _flash_if(def)
			if only_if.is_empty():
				return _fail(out, "it can't be cast as though it had flash")
			if only_if.has("x_max") and int(extra.get("x", 0)) > int(only_if["x_max"]):
				return _fail(out, "X has to be %d or less" % int(only_if["x_max"]))
			if only_if.has("teamwork") and not bool(extra.get("teamwork", false)):
				return _fail(out, "it has to be cast using teamwork")
			## (behold, CR 701.4: one you control, or one shown from your hand; it costs nothing, so it's done whenever it can be)
			if only_if.has("behold") and not _can_behold(pid, obj, str(only_if["behold"])):
				return _fail(out, "you have no %s to behold" % str(only_if["behold"]))
		"flash_paid":
			## "You may cast ~ as though it had flash if you pay {2} more to cast it." (Asinine Antics): the mana cost plus that.
			var extra_flash := flash_for(def)
			if extra_flash == "":
				return _fail(out, "it can't be cast as though it had flash")
			base = base.duplicate_cost()
			base.absorb(ManaCost.parse(extra_flash))
		"flashback":
			if not kw.has("flashback") or obj.zone != EngineEnums.ZoneId.GRAVEYARD:
				return _fail(out, "can't flash this back")
			base = _kcost(pid, obj, "flashback", str(kw.flashback))
			if kw.has("flashback_commander"):
				base = base.duplicate_cost()
				base.generic = maxi(0, base.generic - _commander_mv(pid))
			_pay_key(pid, obj, kw, "flashback", extra, base, out)
			if not bool(out.ok):
				return out
		"escape":
			if not kw.has("escape") or obj.zone != EngineEnums.ZoneId.GRAVEYARD:
				return _fail(out, "can't escape")
			base = _cost(str(kw.escape.cost))
			var others: Array = []
			for oid in _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid):
				if int(oid) != obj.object_id:
					others.append(int(oid))
			var need := int(kw.escape.n)
			if others.size() < need:
				return _fail(out, "needs %d other cards in your graveyard" % need)
			others.sort_custom(func(a, b) -> bool: return _value_of(int(a)) < _value_of(int(b)))
			out["escaping"] = true
			out.exile_ids = others.slice(0, need)
			## (Nethergoyf: as few as it takes for that many card types)
			if (kw.escape as Dictionary).has("types"):
				var seen := {}
				out.exile_ids = []
				while seen.size() < int(kw.escape.types):
					var best := 0
					var more := 0
					for oid2 in others:
						var fresh := _card_types(int(oid2)).filter(func(t: String) -> bool: return not seen.has(t)).size()
						if fresh > more:
							more = fresh
							best = int(oid2)
					if best == 0:
						return _fail(out, "needs cards with %d or more card types among them in your graveyard" % int(kw.escape.types))
					(out.exile_ids as Array).append(best)
					for t2 in _card_types(best):
						seen[t2] = true
			## (Lunar Hatchling: a land you control as well)
			_pay_key(pid, obj, kw, "escape", extra, base, out)
			if not bool(out.ok):
				return out
		"retrace":
			if not kw.has("retrace") or obj.zone != EngineEnums.ZoneId.GRAVEYARD:
				return _fail(out, "can't retrace")
			var land := int(extra.get("discard_id", 0))
			if land == 0:
				for oid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
					var h := _obj(int(oid))
					if h != null and _def(h) != null and _def(h).is_land():
						land = int(oid)
						break
			if land == 0:
				return _fail(out, "needs a land card to discard")
			out.discard_id = land
		"dash":
			if not kw.has("dash"):
				return _fail(out, "no dash")
			base = _kcost(pid, obj, "dash", str(kw.dash))
		"prowl":
			if not kw.has("prowl") or not prowl_ready(pid, def):
				return _fail(out, "prowl needs a matching creature to have hurt a player this turn")
			base = _cost(str(kw.prowl))
		"emerge":
			if not kw.has("emerge"):
				return _fail(out, "no emerge")
			var sac := int(extra.get("sac_id", 0))
			if sac == 0:
				sac = _best_emerge_sac(pid, kw)
			var victim := _obj(sac)
			if victim == null or victim.controller_id != pid or not _emerge_ok(victim, kw):
				return _fail(out, "emerge needs %s to sacrifice" % ("an " + str(kw.emerge_from) if kw.has("emerge_from") else "a creature"))
			out.sac_id = sac
			base = _cost(str(kw.emerge))
			base.generic = maxi(0, base.generic - int(_def(victim).cmc if _def(victim) != null else 0))
		"morph", "megamorph", "disguise":
			if bool(extra.get("masked", false)):
				out["masked"] = true
			elif not (kw.has("morph") or kw.has("megamorph") or kw.has("disguise")):
				return _fail(out, "no morph")
			base = _cost("{3}")
			out.face_down = true
		"madness":
			if not kw.has("madness"):
				return _fail(out, "no madness")
			base = _cost(str(kw.madness))
			_pay_key(pid, obj, kw, "madness", extra, base, out)
			if not bool(out.ok):
				return out
		"miracle":
			if not kw.has("miracle"):
				return _fail(out, "no miracle")
			base = _cost(str(kw.miracle))
		"impending":
			if not kw.has("impending"):
				return _fail(out, "no impending")
			base = _cost(str(kw.impending.cost))
		_:
			var alt := _alt_cost(pid, obj, def, kw, mode, extra, out)
			if not bool(out.ok):
				return out
			if alt != null:
				base = alt
	## Escalate (CR 702.120): the escalate cost once for each mode beyond the first.
	var extra_modes := int(extra.get("escalate", 0))
	if extra_modes > 0 and kw.has("escalate"):
		for _e in extra_modes:
			base.absorb(_cost(str(kw.escalate)))
		_pay_key(pid, obj, kw, "escalate", extra, base, out, extra_modes)
		if not bool(out.ok):
			return out
	out["escalate"] = extra_modes if kw.has("escalate") else 0
	## Gift (CR 702.174): promising the gift is a choice made while casting; it costs nothing.
	out["gift"] = bool(extra.get("gift", false)) and kw.has("gift")
	## "As an additional cost to cast ~, choose a number between 0 and 5" / "blight X": an X that isn't in the mana cost.
	if bool(static_of(def, "x_named", false)):
		var best := x_top(pid, obj)
		var named := int(extra.get("x", maxi(best, 0)))
		if best >= 0 and named > best:
			return _fail(out, "X can't be more than %d" % best)
		extra = extra.merged({"x": named}, true)
		out["x"] = named
		out["x_fixed"] = named
	_additional_costs(pid, obj, def, kw, extra, base, out)
	if not bool(out.ok):
		return out
	## Kicker (CR 702.33): optional extra cost. It comes before X is named: "Kicker {X}" (CR 107.3).
	var kicks := int(extra.get("kicks", 0))
	if kicks > 0:
		if kw.has("multikicker"):
			var mk := _cost(str(kw.multikicker))
			for _i in kicks:
				base.absorb(mk)
		elif kw.has("kicker"):
			var kl: Array = kw.kicker
			## (kick_idx -1: "Kicker {1}{G} and/or {2}{U}", both of them)
			var both := int(extra.get("kick_idx", 0)) < 0 and kl.size() > 1
			var idx := clampi(int(extra.get("kick_idx", 0)), 0, kl.size() - 1)
			var paid: Array = []
			for ki in (kl.size() if both else 1):
				var one := str(kl[ki if both else idx])
				base.absorb(_cost(one))
				paid.append(one)
				if one == "":
					_pay_key(pid, obj, kw, "kicker", extra, base, out)
					if not bool(out.ok):
						return out
			kicks = paid.size()
			out["kick_paid"] = paid
		else:
			kicks = 0
	out.kicks = kicks
	## {X} in a spell's cost (CR 107.3): the caster names X (extra.x); otherwise the largest X that can be paid.
	if base.x > 0:
		var per := base.x
		base.x = 0
		for xa in def.abilities:
			if xa is Ability and (xa as Ability).kind == &"STATIC" and (xa as Ability).static_spec.has("x_only"):
				base.x_only = str((xa as Ability).static_spec["x_only"])
				base.apart = bool((xa as Ability).static_spec.get("x_apart", false))
		## "X is the number of artifact and/or creature cards in an opponent's graveyard as you cast ~."
		var x_now: Variant = static_of(def, "x_now", null)
		if x_now is Dictionary:
			out["x_fixed"] = _amount_for(pid, obj, x_now)
		var want := int(out.get("x_fixed", extra.get("x", -1)))
		var xv := want if want >= 0 else engine.max_x_for(pid, base, per)
		if xv < _least_x(def):
			return _fail(out, "X can't be 0")
		base.name_x(xv * per)
		out["x"] = xv
		if bool(out.get("waterbend_x", false)):
			_waterbent_x = xv
	if obj.zone == EngineEnums.ZoneId.COMMAND:
		var key := def.oracle_id if def.oracle_id != "" else def.name
		var n := int(engine.state.players[pid].commander_cast_count.get(key, 0))
		## ("Rather than pay {2} for each previous time you've cast ~ from the command zone this game, pay 2 life that many times.")
		var in_life := n * int(static_of(def, "tax_in_life", 0))
		if in_life > 0:
			if not engine.state.players[pid].can_pay(int(out.get("life", 0)) + in_life) or engine.cant_pay_with("life"):
				_fail(out, "not enough life to pay %d" % in_life)
				return out
			out.life = int(out.get("life", 0)) + in_life
		else:
			base.generic += n * engine.state.rules.commander_tax_step
	## Strive: "This spell costs {1}{U} more to cast for each target beyond the first." (worked out again once the targets are chosen)
	if def.kw().has("strive"):
		for _st in engine.strive_extra(obj):
			base.absorb(_cost(str(def.kw().strive)))
	## "~ costs {2} less to cast if evidence was collected." (Bite Down on Crime)
	if bool(out.get("evidence", false)) and kw.has("evidence_less"):
		base.generic -= ManaCost.parse(str(kw.evidence_less)).generic
	## What changes its cost sees it as it's being cast (CR 601.2f, 708.4): kicked, or a face-down 2/2 creature spell with nothing else.
	var was := [obj.kicked, obj.face_down, obj.definition]
	obj.kicked = kicks
	if bool(out.get("face_down", false)):
		obj.face_down = true
		obj.definition = Query.face_down_def()
	base.generic = maxi(0, base.generic - engine.cost_reduction(pid, obj))
	var ctax: ManaCost = engine.colored_tax(pid, obj)
	if ctax != null:
		base.absorb(ctax)
	var owed := engine.life_to_cast(pid, obj)
	if owed > 0:
		if not engine.state.players[pid].can_pay(int(out.get("life", 0)) + owed) or engine.cant_pay_with("life"):
			_fail(out, "not enough life to pay %d" % owed)
		out.life = int(out.get("life", 0)) + owed
	base = RulesEngine.CostChanges.colored(engine, pid, obj, base)
	## "As long as ~ is untapped, each spell that would cost less than three mana to cast costs three mana to cast." (after everything else)
	for floor_rule in RulesEngine.RuleWords.standing(engine.state, "cost_floor"):
		var comes_to := base.w + base.u + base.b + base.r + base.g + base.colorless + base.generic + base.choices.size() + base.hybrid.size()
		base.generic += maxi(0, int(floor_rule[1]["cost_floor"]) - comes_to)
	obj.kicked = was[0]
	obj.face_down = was[1]
	obj.definition = was[2]
	## Assist (CR 702.132a): another player pays that much of the generic mana.
	var helped := mini(int(extra.get("assist", 0)), base.generic)
	if helped > 0:
		base.generic -= helped
		out["helper"] = int(extra.get("helper", -1))
	out.cost = RulesEngine.LooseMana.fit(engine, pid, PlayEffects.loosen(pm, base), obj)
	return out


## The part of a keyword's cost that isn't mana ("Buyback—Discard two cards"), `times` over (replicate, squad, escalate).
func _pay_key(pid: int, obj: GameObject, kw: Dictionary, key: String, extra: Dictionary, base: ManaCost, out: Dictionary, times: int = 1) -> void:
	var paid: Dictionary = kw.get("paid", {})
	if not paid.has(key):
		return
	for i in times:
		CastCosts.plan_paid(self, pid, obj, paid[key], "%s%d_" % [key, i], extra, base, out)
		if not bool(out.ok):
			return


## A keyword's cost as the menus show it: "{2}{R}", or "sacrifice a land".
func _ct(kw: Dictionary, key: String) -> String:
	var paid: Dictionary = kw.get("paid", {})
	return "— " + str(paid[key].text) if paid.has(key) else str(kw.get(key, ""))


func _fail(out: Dictionary, why: String) -> Dictionary:
	out.ok = false
	out.error = why
	return out


## Alternative costs (CR 118.9) of the keyword abilities: evoke, blitz, overload, surge, spectacle, prototype,
## freerunning, warp, sneak, mayhem, web-slinging, harmonize, awaken, bestow, mutate, disturb, more than meets the
## eye, cleave, offering, Sephara-style "tap creatures", and casting foretold / plotted / warped / airbent cards from
## exile. Returns the cost, or null when `mode` isn't one of them (then the mana cost is used). Fails `out` when the
## mode can't be used right now.
func _alt_cost(pid: int, obj: GameObject, def: CardDefinition, kw: Dictionary, mode: String, extra: Dictionary, out: Dictionary) -> ManaCost:
	if mode == "":
		return null
	var st := engine.state
	var me: PlayerState = st.players[pid]
	var key := mode.replace("-", "_")
	match mode:
		"evoke", "blitz", "overload", "prototype", "cleave", "mutate", "bestow", "web_slinging", "more_than_meets_the_eye", "warp":
			if not kw.has(key):
				_fail(out, "no %s" % mode)
				return null
			if mode == "warp" and obj.zone != EngineEnums.ZoneId.HAND and not extra.has("own_idx"):
				_fail(out, "warp is cast from your hand")
				return null
			if mode == "web_slinging":
				var tapped_id := int(extra.get("return_id", 0))
				if tapped_id == 0:
					for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
						var o := _obj(int(oid))
						if o != null and o.controller_id == pid and o.tapped and _is_creature(o):
							tapped_id = int(oid)
							break
				if tapped_id == 0:
					_fail(out, "web-slinging needs a tapped creature to return")
					return null
				out["return_ids"] = [tapped_id]
			var c := _kcost(pid, obj, key, str((kw[key] as Dictionary).cost if kw[key] is Dictionary else kw[key]))
			_pay_key(pid, obj, kw, key, extra, c, out)
			return c
		"surge":
			if not kw.has("surge") or me.spells_this_turn.is_empty():
				_fail(out, "surge needs another spell cast this turn")
				return null
			return _cost(str(kw.surge))
		"spectacle":
			var lost := false
			for p in st.players:
				if p.player_id != pid and p.life_lost_this_turn > 0:
					lost = true
			if not kw.has("spectacle") or not lost:
				_fail(out, "spectacle needs an opponent to have lost life this turn")
				return null
			return _cost(str(kw.spectacle))
		"freerunning":
			if not kw.has("freerunning") or not (me.combat_damagers_types.has("Assassin") or me.commander_hit_this_turn):
				_fail(out, "freerunning needs an Assassin or your commander to have dealt combat damage to a player this turn")
				return null
			var frc := _cost(str(kw.freerunning))
			_pay_key(pid, obj, kw, "freerunning", extra, frc, out)
			return frc
		"sneak":
			if not kw.has("sneak"):
				_fail(out, "no sneak")
				return null
			var ub: Array = _unblocked_attackers(pid)
			var rid := int(extra.get("return_id", ub[0] if not ub.is_empty() else 0))
			if not ub.has(rid):
				_fail(out, "sneak needs an unblocked attacker to return")
				return null
			out["return_ids"] = [rid]
			out["sneak_defender"] = engine.defender_of(rid)
			out["sneak_at"] = int((engine.state.combat as CombatState).attacked.get(rid, 0)) if engine.state.combat is CombatState else 0
			return _cost(str(kw.sneak))
		"own_cast":
			return OwnCasts.plan(self, pid, obj, def, extra, out)
		"graveyard_perm":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not _may_cast_from_graveyard(obj, def, pid):
				_fail(out, "nothing lets you cast this from your graveyard right now")
				return null
			return ManaCost.for_card(def.mana_cost, def.cmc)
		"mayhem":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or obj.discarded_turn != st.turn_number or not kw.has("mayhem"):
				_fail(out, "mayhem needs it discarded this turn")
				return null
			return _cost(str(kw.mayhem)) if not (kw.mayhem is bool) else ManaCost.for_card(def.mana_cost, def.cmc)
		"harmonize":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has("harmonize"):
				_fail(out, "harmonize is cast from your graveyard")
				return null
			var hc := _cost(str(kw.harmonize))
			var tap_id := int(extra.get("tap_id", 0))
			var best_p := -1
			if tap_id == 0:
				for oid2 in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
					var o2 := _obj(int(oid2))
					if o2 != null and o2.controller_id == pid and not o2.tapped and _is_creature(o2) and engine.power_of(o2) > best_p:
						best_p = engine.power_of(o2)
						tap_id = int(oid2)
			if tap_id != 0:
				hc.generic = maxi(0, hc.generic - maxi(0, engine.power_of(_obj(tap_id))))
				out["tap_ids"] = [tap_id]
			return hc
		"awaken":
			if not kw.has("awaken"):
				_fail(out, "no awaken")
				return null
			return _cost(str(kw.awaken.cost))
		"disturb":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has("disturb") or def.back_face == null:
				_fail(out, "disturb casts the back face from your graveyard")
				return null
			return _cost(str(kw.disturb))
		"siege":
			## (a defeated Siege's back face, without paying its mana cost: CR 310.11b, AttackTargets.defeated)
			if obj.zone != EngineEnums.ZoneId.EXILE or def.back_face == null:
				_fail(out, "only a defeated Siege")
				return null
			return ManaCost.new()
		"jump_start":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has("jump_start"):
				_fail(out, "jump-start is cast from your graveyard")
				return null
			var dj := int(extra.get("discard_id", 0))
			if dj == 0:
				dj = _worst_in_hand(pid, obj.object_id)
			if dj == 0:
				_fail(out, "jump-start needs a card to discard")
				return null
			out.discard_id = dj
			return ManaCost.for_card(def.mana_cost, def.cmc)
		"aftermath":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or obj.front_def == null:
				_fail(out, "aftermath halves are cast from your graveyard")
			return null
		"adventure", "half":
			## (`def` is that half: RulesEngine.show_half)
			if obj.front_def == null or not (obj.zone in [EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.COMMAND] or engine.can_play_from_exile(pid, obj) \
					or engine.can_play_from_top(pid, obj) or (obj.zone == EngineEnums.ZoneId.GRAVEYARD and not PlayEffects.allowed(engine, pid, obj).is_empty())):
				_fail(out, "no other half")
			return null
		"fuse":
			if not kw.has("fuse") or def.other_half == null or obj.zone != EngineEnums.ZoneId.HAND:
				_fail(out, "fuse casts both halves from your hand")
				return null
			var fc := ManaCost.for_card(def.mana_cost, def.cmc)
			fc.absorb(ManaCost.for_card(def.other_half.mana_cost, def.other_half.cmc))
			return fc
		"foretold":
			if obj.zone != EngineEnums.ZoneId.EXILE or obj.exile_cast != "foretell" or obj.foretold_turn >= st.turn_number:
				_fail(out, "a foretold card is cast on a later turn")
				return null
			return _cost(str(obj.marks.get("foretell_cost", kw.get("foretell", def.mana_cost))))
		"plotted":
			if obj.zone != EngineEnums.ZoneId.EXILE or obj.exile_cast != "plot" or obj.plotted_turn >= st.turn_number:
				_fail(out, "a plotted card is cast on a later turn")
				return null
			return ManaCost.new()
		"warped":
			if obj.zone != EngineEnums.ZoneId.EXILE or obj.exile_cast != "warp" or obj.plotted_turn >= st.turn_number:
				_fail(out, "a warped card can be cast after the turn it was exiled")
				return null
			return ManaCost.for_card(def.mana_cost, def.cmc)
		"airbent":
			if obj.zone != EngineEnums.ZoneId.EXILE or obj.exile_cast != "airbend":
				_fail(out, "not airbent")
				return null
			return _cost("{2}")
		"offering":
			if not kw.has("offering"):
				_fail(out, "no offering")
				return null
			var sac := int(extra.get("sac_id", 0))
			if sac == 0:
				for oid3 in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
					var o3 := _obj(int(oid3))
					if o3 != null and o3.controller_id == pid and _def(o3) != null and Query._subtype_words(_def(o3).type_line).has(str(kw.offering).capitalize()):
						sac = int(oid3)
						break
			if sac == 0:
				_fail(out, "offering needs a %s to sacrifice" % str(kw.offering).capitalize())
				return null
			out.sac_id = sac
			var oc := ManaCost.for_card(def.mana_cost, def.cmc)
			oc.generic = maxi(0, oc.generic - _def(_obj(sac)).cmc)
			return oc
		"free_commander":
			if not kw.has("free_commander") or not _controls_commander(pid):
				_fail(out, "you don't control a commander")
				return null
			return ManaCost.new()
		"alt_cost":
			## "You may return an Island you control to its owner's hand rather than pay ~'s mana cost" (CR 118.9)
			var list: Array = kw.get("alt_cost", [])
			if list.is_empty():
				_fail(out, "no such cost")
				return null
			var ai := clampi(int(extra.get("alt_idx", 0)), 0, list.size() - 1)
			var ac: Dictionary = list[ai]
			if ac.has("condition") and not engine.layers.condition_met(st, obj, ac["condition"]):
				_fail(out, "only if %s" % str(ac.when))
				return null
			var acb := ManaCost.new()
			CastCosts.plan_paid(self, pid, obj, ac, "altc%d_" % ai, extra, acb, out)
			if ac.has("only_from"):
				obj.marks["only_from"] = ac["only_from"]
			return acb
		"alt_pitch":
			## Force of Will: exile a card of that color from your hand (and pay life) instead of the mana cost (CR 118.9).
			if not kw.has("alt_pitch"):
				_fail(out, "no such cost")
				return null
			if bool(kw.alt_pitch.not_your_turn) and engine.state.active_player_id == pid:
				_fail(out, "only when it's not your turn")
				return null
			var plife := int(kw.alt_pitch.life)
			if plife > 0 and not engine.state.players[pid].can_pay(plife):
				_fail(out, "not enough life to pay")
				return null
			var pitch := int(extra.get("pitch_id", 0))
			var pitchable := _pitchable(pid, obj, str(kw.alt_pitch.color))
			if pitch == 0 and not pitchable.is_empty():
				pitch = int(pitchable[0])
			if pitch == 0 or not pitchable.has(pitch):
				_fail(out, "needs another %s card in your hand" % {"W": "white", "U": "blue", "B": "black", "R": "red", "G": "green"}.get(str(kw.alt_pitch.color), "matching"))
				return null
			out.exile_ids = [pitch]
			out.life = int(out.get("life", 0)) + plife
			return ManaCost.new()
		"alt_tap":
			if not kw.has("alt_tap"):
				_fail(out, "no such cost")
				return null
			var need_n := int(kw.alt_tap.n)
			var flyers: Array = []
			for oid4 in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
				var o4 := _obj(int(oid4))
				if o4 != null and o4.controller_id == pid and not o4.tapped and _is_creature(o4) and engine.has_keyword(o4, str(kw.alt_tap.keyword).capitalize()):
					flyers.append(int(oid4))
			if flyers.size() < need_n:
				_fail(out, "needs %d untapped creatures with %s" % [need_n, str(kw.alt_tap.keyword)])
				return null
			out["tap_ids"] = flyers.slice(0, need_n)
			return _cost(str(kw.alt_tap.cost))
	return null


## Additional costs (CR 118.8) chosen while casting: buyback, entwine, replicate, conspire, casualty, bargain, squad,
## offspring, teamwork, collect evidence, splice, spree / tiered modes, and the printed "as an additional cost to cast
## this spell, sacrifice / discard / pay life". Adds to `base` and records what else must be paid in `out`.
func _additional_costs(pid: int, obj: GameObject, def: CardDefinition, kw: Dictionary, extra: Dictionary, base: ManaCost, out: Dictionary) -> void:
	for key in ["buyback", "entwine", "offspring", "sticker_kicker"]:
		if bool(extra.get(key, false)) and kw.has(key):
			base.absorb(_kcost(pid, obj, key, str(kw[key])))
			_pay_key(pid, obj, kw, key, extra, base, out)
			if not bool(out.ok):
				return
			out[key] = true
	## "As an additional cost to cast creature spells, you may pay any amount of mana." (Chorus of the Conclave)
	if int(extra.get("fed", 0)) > 0 and _can_feed(pid, obj):
		base.generic += int(extra["fed"])
		out["fed"] = int(extra["fed"])
	for key2 in ["replicate", "squad"]:
		var n := int(extra.get(key2, 0))
		if n > 0 and kw.has(key2):
			for _i in n:
				base.absorb(_cost(str(kw[key2])))
			_pay_key(pid, obj, kw, key2, extra, base, out, n)
			if not bool(out.ok):
				return
			out[key2] = n
	## Spree (CR 702.172) and tiered (CR 702.183): each chosen mode's extra cost.
	var picked: Array = extra.get("modes", [])
	## (one has to be chosen, however it's cast: the cheapest when nobody said)
	if picked.is_empty() and (kw.has("spree") or kw.has("tiered")):
		var prices := _mode_costs(def)
		var low := -1
		for i in prices.size():
			if low < 0 or _cost(str(prices[i])).cmc() < _cost(str(prices[low])).cmc():
				low = i
		if low >= 0:
			picked = [low]
	if not picked.is_empty():
		var costs := _mode_costs(def)
		for i in picked:
			if int(i) >= 0 and int(i) < costs.size():
				base.absorb(_cost(str(costs[int(i)])))
		out["modes"] = picked.duplicate()
	if bool(extra.get("conspire", false)) and kw.has("conspire"):
		var pair := _conspirators(pid, def)
		if pair.size() < 2:
			_fail(out, "conspire needs two untapped creatures that share a color with it")
			return
		var taps: Array = out.get("tap_ids", [])
		taps.append_array(pair)
		out["tap_ids"] = taps
		out["conspire"] = true
	if bool(extra.get("casualty", false)) and kw.has("casualty"):
		var victims := _creatures_of(pid).filter(func(c): return engine.power_of(c) >= int(kw.casualty)).map(func(c): return c.object_id)
		if victims.is_empty():
			_fail(out, "casualty needs a creature with power %d or more" % int(kw.casualty))
			return
		victims.sort_custom(func(a, b) -> bool: return CastCosts.price(self, int(a), "sacrifice") < CastCosts.price(self, int(b), "sacrifice"))
		var given_up := choose_for(out, extra, "casualty", victims, 1, "sacrifice for casualty")
		out["sac_ids"] = (out.get("sac_ids", []) as Array) + given_up
		## ("Casualty X. The copy isn't legendary and has starting loyalty X.")
		if kw.has("casualty_x"):
			out["casualty_power"] = maxi(0, engine.power_of(engine.state.objects.get(int(given_up[0]))))
		out["casualty"] = true
	if bool(extra.get("bargain", false)) and kw.has("bargain"):
		var bait := CastCosts.pool(self, pid, obj, {"kind": "sacrifice", "query": {"any": [{"type": "artifact"}, {"type": "enchantment"}, {"token": true}]}}, out)
		if bait.is_empty():
			_fail(out, "bargain needs an artifact, enchantment or token to sacrifice")
			return
		out["sac_ids"] = (out.get("sac_ids", []) as Array) + choose_for(out, extra, "bargain", bait, 1, "sacrifice for bargain")
		out["bargain"] = true
	if bool(extra.get("teamwork", false)) and kw.has("teamwork"):
		var team := crew_creatures(pid, obj, int(kw.teamwork), "teamwork")
		if team.is_empty():
			_fail(out, "teamwork needs creatures with total power %d" % int(kw.teamwork))
			return
		out["tap_ids"] = (out.get("tap_ids", []) as Array) + team
		out["team_ids"] = team
		out["teamwork"] = true
	if bool(extra.get("evidence", false)) and kw.has("collect_evidence"):
		var ev := _evidence(pid, obj.object_id, int(kw.collect_evidence))
		if ev.is_empty():
			_fail(out, "not enough mana value in your graveyard to collect evidence %d" % int(kw.collect_evidence))
			return
		out.exile_ids = (out.exile_ids as Array) + ev
		out["evidence"] = true
	## Splice onto Arcane (CR 702.47): reveal splice cards from your hand and pay their splice costs.
	for sid in extra.get("splice", []):
		var sc := _obj(int(sid))
		if sc == null or sc.zone != EngineEnums.ZoneId.HAND or _def(sc) == null or not _def(sc).kw().has("splice"):
			continue
		if not _splice_fits(def, _def(sc)):
			continue
		base.absorb(_cost(str(_def(sc).kw().splice.cost)))
		_pay_key(pid, sc, _def(sc).kw(), "splice", extra, base, out)
		if not bool(out.ok):
			return
		out["splice"] = (out.get("splice", []) as Array) + [int(sid)]
	## Waterbend (CR 701.67): "as an additional cost, [you may] waterbend {N}" adds N generic; artifacts and
	## creatures can be tapped for up to N of it (see cover()).
	if kw.has("waterbend_cost"):
		var wbc: Dictionary = kw.waterbend_cost
		if str(wbc.n) == "X":
			## (X is named as it's cast: plan() turns it into mana and remembers how much of it is the waterbend cost)
			base.x += 1
			out["waterbend_x"] = true
		elif not bool(wbc.optional) or bool(extra.get("waterbend", false)):
			base.generic += int(wbc.n)
			out["waterbend"] = int(wbc.n)
	## "As an additional cost to cast this spell, sacrifice a creature or pay {3}{B}." and the like (CR 118.8): CastCosts.
	if kw.has("add_cost"):
		CastCosts.plan_costs(self, pid, obj, kw.add_cost, extra, base, out)
		if not bool(out.ok):
			return
	## "Spells cost an additional "Sacrifice a Swamp" to cast for each black mana symbol in their mana costs." (Drought; face down it has none)
	for pair in RulesEngine.RuleWords.standing(engine.state, "pip_toll"):
		var toll: Dictionary = pair[1]["pip_toll"]
		var owed := 0 if str(extra.get("mode", "")) in ["morph", "megamorph", "disguise"] else CastCosts.pips(def.mana_cost, str(toll["pip"]))
		if owed > 0:
			CastCosts.plan_paid(self, pid, obj, {"parts": [[{"kind": "sacrifice", "n": owed, "query": toll["query"], "text": "sacrifice %s for each {%s} in its mana cost" % [str(toll["noun"]), str(toll["pip"])]}]]},
				"toll%d_" % (pair[0] as GameObject).object_id, extra, base, out)
			if not bool(out.ok):
				return


## The cards that pay a cost with a choice: the caster's picks (extra.cost_picks[key], ids from `pool`), else the first ones. What
## there was to choose is noted in out.choosing, so the table can ask before the spell is cast (GameSession.cast_auto).
func choose_for(out: Dictionary, extra: Dictionary, key: String, pool: Array, need: int, verb: String) -> Array:
	var raw: Variant = extra.get("cost_picks", {})
	var want: Array = (raw as Dictionary).get(key, []) if raw is Dictionary else (raw if raw is Array else [])
	var ids: Array = []
	for w in want:
		if pool.has(int(w)) and not ids.has(int(w)):
			ids.append(int(w))
	if ids.size() == need:
		return ids
	if need > 0 and pool.size() > need:
		out["choosing"] = (out.get("choosing", []) as Array) + [{"index": key, "need": need, "candidates": pool, "verb": verb}]
	return pool.slice(0, need)


## The cheapest card in hand to throw away (lands beyond what's needed first), or 0.
func _worst_in_hand(pid: int, not_id: int, also_not: Array = []) -> int:
	var best := 0
	var best_v := 100000
	for hid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
		if int(hid) == not_id or also_not.has(int(hid)):
			continue
		var v := _value_of(int(hid))
		if v < best_v:
			best_v = v
			best = int(hid)
	return best


## Two untapped creatures you control that share a color with the spell (conspire, CR 702.78a).
func _conspirators(pid: int, def: CardDefinition) -> Array:
	var out: Array = []
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null or o.controller_id != pid or o.tapped or not _is_creature(o) or _def(o) == null:
			continue
		for c in o.colors_now():
			if def.colors.has(c):
				out.append(int(oid))
				break
		if out.size() >= 2:
			break
	return out


## Graveyard cards (not `not_id`) with total mana value `n` or more, wasting as little as possible (CR 701.59a).
func _evidence(pid: int, not_id: int, n: int, query: Dictionary = {}) -> Array:
	var gy: Array = []
	for gid in _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid):
		if int(gid) != not_id and _def(_obj(int(gid))) != null and (query.is_empty() or Query._matches(_obj(int(gid)), _obj(not_id), query)):
			gy.append(int(gid))
	gy.sort_custom(func(a, b) -> bool: return _def(_obj(int(a))).cmc > _def(_obj(int(b))).cmc)
	var picked: Array = []
	var total := 0
	for g in gy:
		if total >= n:
			break
		picked.append(g)
		total += _def(_obj(int(g))).cmc
	return picked if total >= n else []


## The extra costs of a spree / tiered spell's modes, in printed order ("+ {1} — ..." / "• {2} — ...").
func _mode_costs(def: CardDefinition) -> Array:
	var out: Array = []
	for line in def.oracle_text.split("\n"):
		var priced := OracleIr.paid_mode(str(line))
		if not priced.is_empty():
			out.append(str(priced["cost"]))
	return out


## The other cards of `color` in `pid`'s hand a pitch cost (Force of Will) could exile, least valuable first.
func _pitchable(pid: int, spell: GameObject, color: String) -> Array:
	var out: Array = []
	for hid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
		var h := _obj(int(hid))
		if h == null or (spell != null and h.object_id == spell.object_id) or not h.colors_now().has(color):
			continue
		out.append(int(hid))
	out.sort_custom(func(a, b) -> bool: return _value_of(int(a)) < _value_of(int(b)))
	return out


func _value_of(oid: int) -> int:
	var o := _obj(oid)
	var d := _def(o)
	if d == null:
		return 0
	return d.cmc * 2 + (0 if d.is_land() else 3)


## "Splice onto Arcane" / "Splice onto instant or sorcery" (CR 702.47): the spell has one of those types.
func _splice_fits(spell: CardDefinition, card: CardDefinition) -> bool:
	for w in str(card.kw().splice.onto).split(" or "):
		if spell.type_line.to_lower().contains(str(w).strip_edges()):
			return true
	return false


## What emerge can sacrifice: a creature, or an artifact with "emerge from artifact" (CR 702.119b).
func _emerge_ok(o: GameObject, kw: Dictionary) -> bool:
	if kw.has("emerge_from"):
		return Query._matches(o, o, {"type": str(kw.emerge_from)})
	return _is_creature(o)


func _best_emerge_sac(pid: int, kw: Dictionary) -> int:
	var best := 0
	var best_cmc := -1
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null or o.controller_id != pid or not _emerge_ok(o, kw) or _def(o) == null:
			continue
		if _def(o).cmc > best_cmc:
			best_cmc = _def(o).cmc
			best = int(oid)
	return best


## Prowl (CR 702.76): a creature that shares a type with the card dealt combat damage to a player this turn.
func prowl_ready(pid: int, def: CardDefinition) -> bool:
	var have: Array = engine.state.players[pid].combat_damagers_types
	var parts := def.type_line.split("—")
	var words: Array = Array(parts[0].strip_edges().split(" ", false))
	if parts.size() > 1:
		words.append_array(Array(parts[1].strip_edges().split(" ", false)))
	for t in words:
		if have.has(str(t)):
			return true
	return false


# --- Paying with creatures and cards (convoke, delve) -----------------------------------------------

## Fills a shortfall in `cost` (hybrid already resolved) with tapped creatures (convoke) and exiled graveyard cards
## (delve). Returns {ok, tap_ids, exile_ids, cost (what is left to pay with mana)}.
func cover(pid: int, obj: GameObject, cost: ManaCost) -> Dictionary:
	var out := {"ok": false, "tap_ids": [], "exile_ids": [], "cost": cost}
	var kw := kw_of(obj)
	var c := cost.duplicate_cost()
	var creatures: Array = []
	var gy: Array = []
	if kw.has("convoke"):
		for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
			var o := _obj(int(oid))
			if o != null and o.controller_id == pid and not o.tapped and _is_creature(o):
				creatures.append(int(oid))
		## (those that make mana last: tapped for mana they pay just as much)
		creatures.sort_custom(func(a, b) -> bool: return _improvise_rank(int(a)) < _improvise_rank(int(b)))
	if kw.has("delve"):
		gy = _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid)
		gy.sort_custom(func(a, b) -> bool: return _value_of(int(a)) < _value_of(int(b)))
	## Improvise (CR 702.126): each untapped artifact you tap pays for {1}. Mana rocks are kept for mana.
	var artifacts: Array = []
	if kw.has("improvise"):
		for aid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
			var ao := _obj(int(aid))
			if ao != null and ao.controller_id == pid and not ao.tapped and _def(ao) != null and _def(ao).type_line.contains("Artifact"):
				artifacts.append(int(aid))
		artifacts.sort_custom(func(a, b) -> bool: return _improvise_rank(int(a)) < _improvise_rank(int(b)))
	## Waterbend (CR 701.67b): artifacts and creatures tapped for up to N generic of the waterbend cost only.
	## ("You can't spend mana to cast ~.": all of it has to be paid like this)
	var bare := takes_no_mana(obj)
	var wb_left := _waterbend_allowance(obj, kw)
	var wb_helpers: Array = _waterbend_helpers(pid, obj.object_id) if wb_left > 0 else []
	var guard := 0
	## (what's tapped for this makes no mana for the rest: tapped while the sums are done, and only then)
	var held: Array = []
	var hold := func(oid: int) -> void:
		var one := _obj(oid)
		if one != null and not one.tapped:
			one.tapped = true
			held.append(one)
	while (not c.is_zero() if bare else not engine._can_afford_plain(pid, c)) and guard < 60:
		guard += 1
		if not gy.is_empty() and c.generic > 0:
			out.exile_ids.append(int(gy.pop_front()))
			c.generic -= 1
			continue
		if not artifacts.is_empty() and c.generic > 0:
			out.tap_ids.append(int(artifacts.pop_front()))
			hold.call(int(out.tap_ids.back()))
			c.generic -= 1
			continue
		if wb_left > 0 and c.generic > 0:
			var wid := 0
			while not wb_helpers.is_empty() and wid == 0:
				var cand := int(wb_helpers.pop_front())
				if not out.tap_ids.has(cand):
					wid = cand
			if wid != 0:
				out.tap_ids.append(wid)
				hold.call(wid)
				c.generic -= 1
				wb_left -= 1
				continue
		if not creatures.is_empty():
			var cid := int(creatures.pop_front())
			out.tap_ids.append(cid)
			var cd := _def(_obj(cid))
			var hit := false
			if cd != null:
				for col in cd.colors:
					var key := str(col).to_lower()
					if int(c.get(key)) > 0:
						c.set(key, int(c.get(key)) - 1)
						hit = true
						break
			if not hit and c.generic > 0:
				c.generic -= 1
				hit = true
			if hit:
				hold.call(cid)
			else:
				out.tap_ids.pop_back()
			continue
		break
	out.ok = c.is_zero() if bare else engine._can_afford_plain(pid, c)
	for one in held:
		(one as GameObject).tapped = false
	out.cost = c
	return out


# --- Dredge (CR 702.52) -------------------------------------------------------------------------------

## Cards in `pid`'s graveyard with dredge N that could replace a draw now (the library needs N cards): [{id, n}].
func dredge_cards(pid: int) -> Array:
	var out: Array = []
	var lib := engine.library_size(pid)
	for gid in _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid):
		var d := _def(_obj(int(gid)))
		if d == null:
			continue
		var n := int(kw_of(_obj(int(gid))).get("dredge", 0))
		if n > 0 and lib >= n:
			out.append({"id": int(gid), "n": n})
	return out


## Mills N cards and returns the dredge card to its owner's hand instead of drawing. False if it can't be dredged.
func do_dredge(pid: int, card_id: int) -> bool:
	for opt in dredge_cards(pid):
		if int(opt.id) != card_id:
			continue
		var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, pid)
		for _i in int(opt.n):
			if lib == null or lib.is_empty():
				break
			engine.state.zones.move(int(lib.object_ids[0]), EngineEnums.ZoneId.GRAVEYARD, pid)
		engine.state.zones.move(card_id, EngineEnums.ZoneId.HAND, pid)
		return true
	return false


## How much generic mana of `obj`'s cast may be paid by tapping (printed waterbend additional cost; an optional one
## only once the player chose to pay it).
func _waterbend_allowance(obj: GameObject, kw: Dictionary) -> int:
	if not kw.has("waterbend_cost"):
		## ("cast it by waterbending {X} rather than paying its mana cost, where X is its mana value")
		return RulesEngine.mana_value(obj) if obj != null and (obj.marks.get("permits", []) as Array).any(func(pm: Dictionary) -> bool: return bool(pm.get("bend", false))) else 0
	var wbc: Dictionary = kw.waterbend_cost
	if str(wbc.n) == "X":
		return _waterbent_x
	if not bool(wbc.optional):
		return int(wbc.n)
	return int(wbc.n) if int(engine._cast_plan.get("waterbend", 0)) > 0 else 0


## Untapped artifacts and creatures `pid` controls that could be tapped for waterbend, best to tap first.
func _waterbend_helpers(pid: int, except_id: int, creatures_only: bool = false) -> Array:
	var out: Array = []
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null or o.controller_id != pid or o.tapped or int(oid) == except_id or _def(o) == null:
			continue
		if _is_creature(o) or (not creatures_only and _def(o).type_line.contains("Artifact")):
			out.append(int(oid))
	out.sort_custom(func(a, b) -> bool: return _improvise_rank(int(a)) < _improvise_rank(int(b)))
	return out


## Waterbend {N} in an activated ability's cost: taps artifacts and creatures (other than the source) to pay up to
## N of the generic mana the player's mana sources can't. Returns the cost still to pay with mana; nothing is tapped
## unless the whole cost can then be paid.
## `creatures_only`: "For each mana in this ability's activation cost, you may tap an untapped creature you control rather than pay that mana."
## `ask_only`: nothing stays tapped, it's only to know whether it could be paid.
func cover_waterbend(pid: int, src: GameObject, cost: ManaCost, n: int, creatures_only: bool = false, ask_only: bool = false) -> ManaCost:
	var c := cost.duplicate_cost()
	var helpers := _waterbend_helpers(pid, src.object_id if src != null else 0, creatures_only)
	var taps: Array = []
	while not engine._can_afford_plain(pid, c) and c.generic > 0 and taps.size() < n and not helpers.is_empty():
		taps.append(int(helpers.pop_front()))
		## (what's tapped for this makes no mana for the rest)
		_obj(int(taps.back())).tapped = true
		c.generic -= 1
	var fine := engine._can_afford_plain(pid, c)
	if not fine or ask_only:
		for tid in taps:
			_obj(int(tid)).tapped = false
	return c if fine else cost


## Artifacts that make mana are tapped for improvise last (CR 702.126: they could pay with mana instead).
func _improvise_rank(oid: int) -> int:
	var o := _obj(oid)
	var d := _def(o)
	if d == null:
		return 0
	var r := 0
	for a in d.abilities:
		if a is Ability and (a as Ability).kind == &"MANA":
			r += 10
	if engine.is_creature_now(o):
		r += 5
	return r


## True if `cost` can be paid for `obj` with mana, convoke and delve (what the gold border asks).
## `locked`: permanents this cast taps for something else (plan's tap_ids), so not for mana.
func afford(pid: int, obj: GameObject, cost: ManaCost, locked: Array = []) -> bool:
	var saved := engine._afford_ctx
	var saved_ab := engine._afford_is_ability
	var saved_locked := engine.mana_locked
	if not locked.is_empty():
		engine.mana_locked = locked
	engine._afford_ctx = obj
	engine._afford_is_ability = false
	var ok := _afford_inner(pid, obj, cost)
	engine._afford_ctx = saved
	engine._afford_is_ability = saved_ab
	engine.mana_locked = saved_locked
	return ok


## "You can't spend mana to cast ~." (Hogaak)
static func takes_no_mana(obj: GameObject) -> bool:
	return obj != null and obj.definition is CardDefinition and static_of(obj.definition as CardDefinition, "no_mana", null) != null


func _afford_inner(pid: int, obj: GameObject, cost: ManaCost) -> bool:
	if engine.can_afford(pid, cost) and (not takes_no_mana(obj) or cost.is_zero()):
		return true
	var kw := kw_of(obj)
	if not (kw.has("convoke") or kw.has("delve") or kw.has("improvise") or kw.has("waterbend_cost")):
		return false
	for v in engine.hybrid_variants(cost):
		if int(v.life) > 0 and not engine.state.players[pid].can_pay(int(v.life)):
			continue
		if bool(cover(pid, obj, v.cost).ok):
			return true
	return false


# --- Special cast options for the table -----------------------------------------------------------

## The values of X the player can pay for right now, largest first (up to 20 of them, and 0).
## X of the "waterbend {X}" last planned: how much of the cost artifacts and creatures may be tapped for.
var _waterbent_x: int = 0


## Whether its caster names X: {X} in its mana cost, or "As an additional cost to cast ~, waterbend {X}."
func asks_x(def: CardDefinition) -> bool:
	return def.mana_cost.contains("{X}") or str((def.kw().get("waterbend_cost", {}) as Dictionary).get("n", "")) == "X" or bool(static_of(def, "x_named", false))


## The most X can be by what the spell says itself ("X can't be greater than ..."); -1: it says nothing.
func x_top(pid: int, obj: GameObject) -> int:
	var most: Variant = static_of(_def(obj), "x_most", null)
	if most is int or most is float:
		return int(most)
	if not most is Dictionary:
		return -1
	## (worked out without an X, which is what's being asked for)
	var asks := StackEntry.new()
	asks.source_id = obj.object_id
	asks.controller_id = pid
	return maxi(0, engine.executor._value(engine, asks, obj, most))


## "X can't be 0."
static func _least_x(def: CardDefinition) -> int:
	return maxi(int(static_of(def, "x_least", 0)), int(def.kw().get("kicker_x_least", 0)))


## An amount as it is now for a card its owner is thinking of casting.
func _amount_for(pid: int, obj: GameObject, n: Dictionary) -> int:
	var asks := StackEntry.new()
	asks.source_id = obj.object_id
	asks.controller_id = pid
	return maxi(0, engine.executor._value(engine, asks, obj, n))


func x_choices(pid: int, obj: GameObject, extra: Dictionary = {}) -> Array:
	var out: Array = []
	var x_now: Variant = static_of(_def(obj), "x_now", null)
	if x_now is Dictionary:
		var only := plan(pid, obj, extra)
		return [_amount_for(pid, obj, x_now)] if bool(only.ok) and afford(pid, obj, only.cost, only.get("tap_ids", [])) else []
	var sp := _def(obj).spell_ability() if _def(obj) != null else null
	var cap := TargetingManager.TargetGroups.x_cap(engine, sp.targets, obj.object_id) if sp != null else -1
	var top := x_top(pid, obj)
	if top >= 0:
		cap = top if cap < 0 else mini(cap, top)
	for x in range(_least_x(_def(obj)), 41):
		if cap >= 0 and x > cap:
			break
		var pl := plan(pid, obj, extra.merged({"x": x}, true))
		if x == 0 and str(pl.get("error", "")).contains("X can't be 0"):
			continue
		if not bool(pl.ok) or not afford(pid, obj, pl.cost, pl.get("tap_ids", [])):
			break
		out.push_front(x)
	if out.size() > 21:
		out = out.slice(0, 20) + [0]
	return out


## Every way the player could cast `obj` from where it is now: [{label, detail, extra}]. The first is the plain cast. A modal
## double-faced card lists the ways to cast each face (CR 712.11b); a land face is played, not cast.
func cast_options(pid: int, obj: GameObject) -> Array:
	var front := _def(obj)
	var out: Array = [] if front != null and front.modal_dfc and front.is_land() else face_options(pid, obj)
	if engine.show_back(obj):
		var back := _def(obj)
		if not back.is_land():
			for o in face_options(pid, obj):
				var od: Dictionary = o
				od["label"] = "%s: %s" % [back.name, str(od.label)]
				od.extra["face"] = "back"
				out.append(od)
		engine.show_front(obj)
	return out


## The ways to cast the face that is showing.
func face_options(pid: int, obj: GameObject) -> Array:
	var whole := _def(obj)
	if whole == null or whole.other_half == null or obj.front_def != null or obj.face_down:
		return _face_options(pid, obj)
	## (a split card's left half alone, or the creature of an adventure card, then the other half)
	var out: Array = []
	if not PlayEffects.allowed(engine, pid, obj).has("as"):
		var turned := engine.show_half(obj, "")
		for o in _face_options(pid, obj):
			var od: Dictionary = o
			if turned:
				od["label"] = "%s: %s" % [whole.first_half().name, str(od["label"])] if str(od["label"]) != "Cast" else "Cast: %s" % whole.first_half().name
			out.append(od)
		if turned:
			engine.show_front(obj)
	out.append_array(half_options(pid, obj))
	if whole.kw().has("fuse") and obj.zone == EngineEnums.ZoneId.HAND:
		out.append(_opt("Fuse (cast both halves)", "%s + %s" % [whole.first_half().mana_cost, whole.other_half.mana_cost], {"mode": "fuse"}))
	return out


## The ways to cast the other half of the card from where it is.
func half_options(pid: int, obj: GameObject) -> Array:
	var whole := _def(obj)
	var mode := half_mode(whole)
	var out: Array = []
	if mode == "" or obj.front_def != null:
		return out
	var pm := PlayEffects.allowed(engine, pid, obj)
	if str(pm.get("not_as", "")) == mode:
		return out
	match obj.zone:
		EngineEnums.ZoneId.HAND, EngineEnums.ZoneId.COMMAND:
			if mode == "aftermath":
				return out
		EngineEnums.ZoneId.EXILE:
			if mode == "aftermath" or obj.exile_cast != "" or obj.marks.has("prepared_by") or not engine.can_play_from_exile(pid, obj):
				return out
		EngineEnums.ZoneId.LIBRARY:
			if mode == "aftermath":
				return out
		EngineEnums.ZoneId.GRAVEYARD:
			if not (mode == "aftermath" and obj.owner_id == pid) and str(pm.get("as", "")) != mode:
				return out
		_:
			return out
	if not engine.show_half(obj, mode):
		return out
	## ("you may cast creature spells from the top of your library" says nothing about the creature's adventure)
	if obj.zone == EngineEnums.ZoneId.LIBRARY and not engine.can_play_from_top(pid, obj):
		engine.show_front(obj)
		return out
	var half := _def(obj)
	var plain := "%s: %s %s" % ["Adventure" if mode == "adventure" else "Cast", half.name, half.mana_cost]
	var ways: Array = []
	if obj.zone == EngineEnums.ZoneId.GRAVEYARD:
		ways.append(_opt("Cast", "", {}))
		for cx in (x_choices(pid, obj) if asks_x(half) else []):
			ways.append(_opt("Cast with X = %d" % cx, "X is %d" % cx, {"x": cx}))
	else:
		ways = _face_options(pid, obj)
	engine.show_front(obj)
	for w in ways:
		var one: Dictionary = w
		var ex: Dictionary = (one["extra"] as Dictionary).duplicate()
		if ex.has("mode"):
			continue
		if ex.is_empty():
			one["label"] = plain
			one["detail"] = {"adventure": "Then the creature can be cast from exile", "aftermath": "Exiled afterwards"}.get(mode, "The other half of the card")
		else:
			one["label"] = "%s: %s" % [half.name, str(one["label"])]
		ex["mode"] = mode
		one["extra"] = ex
		out.append(one)
	return out


func _face_options(pid: int, obj: GameObject) -> Array:
	var out: Array = []
	var def := _def(obj)
	if def == null:
		return out
	var kw := kw_of(obj)
	var zone := obj.zone
	var pm := PlayEffects.allowed(engine, pid, obj)
	## (a card you may cast from exile is cast like one in hand: X, kicker and other costs included)
	var from_exile := zone == EngineEnums.ZoneId.EXILE and obj.exile_cast == "" and not obj.marks.has("prepared_by") and engine.can_play_from_exile(pid, obj)
	if from_exile and bool(pm.get("free", false)):
		out.append(_opt(PlayEffects.label(pm, def), PlayEffects.detail(pm), {}))
		if kw.has("kicker"):
			for i in (kw.kicker as Array).size():
				out.append(_opt("Cast for free with kicker %s" % str(kw.kicker[i]), "Pay the extra cost", {"kicks": 1, "kick_idx": i}))
			if (kw.kicker as Array).size() > 1:
				out.append(_opt("Cast for free with both kickers", "Pay both extra costs", {"kicks": 2, "kick_idx": -1}))
	elif zone == EngineEnums.ZoneId.LIBRARY and not engine.can_play_from_top(pid, obj):
		return OwnCasts.options(self, pid, obj, def)
	elif zone == EngineEnums.ZoneId.HAND or zone == EngineEnums.ZoneId.COMMAND or from_exile or zone == EngineEnums.ZoneId.LIBRARY:
		var xs: Array = x_choices(pid, obj) if asks_x(def) else []
		var front := def.first_half()
		var how := "Cast" if front == def else "Cast: %s" % front.name
		out.append(_opt(how, front.mana_cost if xs.is_empty() else "%s, with the largest X you can pay (%d)" % [front.mana_cost, int(xs[0])], {}))
		## {X} in the mana cost (CR 601.2b): the caster names X before anything else. "Cast" takes the largest that can be paid.
		if asks_x(def):
			for cx in xs:
				out.append(_opt("Cast with X = %d" % cx, "X is %d" % cx, {"x": cx}))
		var quick := _flash_if(def)
		if quick.has("x_max"):
			for fx in xs.filter(func(n: int) -> bool: return n <= int(quick["x_max"])):
				out.append(_opt("Cast as though it had flash, X = %d" % fx, "Any time you could cast an instant", {"mode": "flash_if", "x": fx}))
		elif not quick.is_empty():
			out.append(_opt("Cast as though it had flash%s" % (" using teamwork" if quick.has("teamwork") else ", on a commander"), "Any time you could cast an instant",
				{"mode": "flash_if", "teamwork": true} if quick.has("teamwork") else {"mode": "flash_if"}))
		if flash_for(def) != "" and not def.is_instant():
			out.append(_opt("Cast as though it had flash (+%s)" % flash_for(def), "Any time you could cast an instant", {"mode": "flash_paid"}))
		## "As an additional cost, sacrifice a creature or pay {3}{B}" / "pay X life" / "you may sacrifice any number of creatures".
		if kw.has("add_cost"):
			out.append_array(CastCosts.options(self, pid, obj, kw.add_cost, def.mana_cost.contains("{X}") or bool(static_of(def, "x_named", false))))
		if kw.has("kicker"):
			var kl: Array = kw.kicker
			for i in kl.size():
				var kicked := "Cast with kicker %s" % (str(kl[i]) if str(kl[i]) != "" else _ct(kw, "kicker"))
				out.append(_opt(kicked, "Pay the extra cost", {"kicks": 1, "kick_idx": i}))
				## ("Kicker {X}", or a kicked spell with {X} of its own: X is named too, CR 601.2b)
				if asks_x(def) or str(kl[i]).contains("{X}"):
					for kx in x_choices(pid, obj, {"kicks": 1, "kick_idx": i}):
						out.append(_opt("%s, X = %d" % [kicked, kx], "X is %d" % kx, {"kicks": 1, "kick_idx": i, "x": kx}))
			if kl.size() > 1:
				out.append(_opt("Cast with both kickers", "Pay both extra costs", {"kicks": 2, "kick_idx": -1}))
		if kw.has("multikicker"):
			for n in [1, 2, 3]:
				var often := "Cast kicked %d time%s" % [n, "" if n == 1 else "s"]
				out.append(_opt(often, "Multikicker %s each" % str(kw.multikicker), {"kicks": n}))
				for mx in (x_choices(pid, obj, {"kicks": n}) if asks_x(def) else []):
					out.append(_opt("%s, X = %d" % [often, mx], "X is %d" % mx, {"kicks": n, "x": mx}))
		if kw.has("waterbend_cost") and bool(kw.waterbend_cost.optional):
			out.append(_opt("Cast, waterbending {%d}" % int(kw.waterbend_cost.n), "Pay the extra cost; tap artifacts and creatures for up to %d of it" % int(kw.waterbend_cost.n), {"waterbend": true}))
		if kw.has("dash"):
			out.append(_opt("Dash %s" % str(kw.dash), "Haste; returns to hand at end of turn", {"mode": "dash"}))
		if kw.has("prowl") and prowl_ready(pid, def):
			out.append(_opt("Prowl %s" % str(kw.prowl), "A matching creature dealt combat damage this turn", {"mode": "prowl"}))
		if kw.has("emerge"):
			for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
				var o := _obj(int(oid))
				if o != null and o.controller_id == pid and _emerge_ok(o, kw) and out.size() < 12:
					out.append(_opt("Emerge %s, sacrifice %s" % [str(kw.emerge), _label(o)], "Cost is reduced by its mana value", {"mode": "emerge", "sac_id": int(oid)}))
		for key in ["morph", "megamorph", "disguise"]:
			if kw.has(key):
				out.append(_opt("Cast face down {3}", "A 2/2 creature; turn up for %s" % _ct(kw, key).trim_prefix("— "), {"mode": "morph"}))
				break
		if kw.has("impending"):
			out.append(_opt("Impending %d — %s" % [int(kw.impending.n), str(kw.impending.cost)],
				"Enters with %d time counters; not a creature until the last is removed (one each end step)" % int(kw.impending.n), {"mode": "impending"}))
		## Escalate: choose how many modes now (each one past the first costs the escalate cost).
		if kw.has("escalate"):
			var n_modes := _mode_count(def)
			for k in range(1, n_modes):
				out.append(_opt("Cast with %d modes" % (k + 1), "Escalate %s × %d" % [_ct(kw, "escalate"), k], {"escalate": k}))
		## Gift: promise the gift (the opponent gets it) for the "if the gift was promised" bonus.
		if kw.has("gift"):
			var plain := out.duplicate()
			for o in plain:
				var od: Dictionary = o
				var ex2: Dictionary = (od.extra as Dictionary).duplicate()
				ex2["gift"] = true
				out.append(_opt("%s — promise the gift" % str(od.label), "Your opponent gets the gift (%s); the gift bonus happens" % _gift_text(str(kw.gift)), ex2))
		_more_hand_options(pid, obj, def, kw, out)
		## ("You may pay {W}{U}{B}{R}{G} rather than pay the mana cost for spells you cast.": Fist of Suns; its place in exile adds nothing here)
		out.append_array(OwnCasts.priced(self, pid, obj, def))
		if from_exile and not pm.is_empty() and not out.is_empty() and str((out[0] as Dictionary).label).begins_with("Cast"):
			(out[0] as Dictionary)["label"] = PlayEffects.label(pm, def)
			(out[0] as Dictionary)["detail"] = PlayEffects.detail(pm)
	elif zone == EngineEnums.ZoneId.EXILE:
		## "You may play it this turn" (impulse draw and similar): a plain cast from exile for its controller.
		if engine.can_play_from_exile(pid, obj) and obj.exile_cast == "":
			var prep: GameObject = _obj(int(obj.marks.get("prepared_by", 0)))
			out.append(_opt("Cast %s" % def.mana_cost, "%s is prepared: cast a copy of its spell" % _label(prep) if prep != null else "You may play it from exile until the end of the turn", {}))
		match obj.exile_cast:
			"foretell":
				if obj.foretold_turn < engine.state.turn_number:
					out.append(_opt("Cast foretold %s" % str(obj.marks.get("foretell_cost", kw.get("foretell", def.mana_cost))), "Foretold on an earlier turn", {"mode": "foretold"}))
			"plot":
				if obj.plotted_turn < engine.state.turn_number:
					out.append(_opt("Cast plotted (free)", "Without paying its mana cost, as a sorcery", {"mode": "plotted"}))
			"warp":
				if obj.plotted_turn < engine.state.turn_number:
					out.append(_opt("Cast %s" % def.mana_cost, "Warped earlier; cast it from exile", {"mode": "warped"}))
			"airbend":
				out.append(_opt("Cast for {2}", "Airbent: {2} instead of its mana cost", {"mode": "airbent"}))
		out.append_array(OwnCasts.options(self, pid, obj, def))
	elif zone == EngineEnums.ZoneId.GRAVEYARD:
		if not pm.is_empty() and not pm.has("as"):
			out.append(_opt(PlayEffects.label(pm, def), PlayEffects.detail(pm), {}))
		if not engine.yard_is(pid, obj):
			return out + (OwnCasts.priced(self, pid, obj, def) if not def.is_land() else [])
		if _may_cast_from_graveyard(obj, def, pid):
			out.append(_opt("Cast %s" % def.mana_cost, "Allowed from your graveyard right now", {"mode": "graveyard_perm"}))
		out.append_array(OwnCasts.options(self, pid, obj, def))
		if kw.has("jump_start"):
			out.append(_opt("Jump-start %s" % def.mana_cost, "Discard a card as well; exiled afterwards", {"mode": "jump_start"}))
		if kw.has("disturb") and def.back_face != null:
			out.append(_opt("Disturb %s" % str(kw.disturb), "Cast %s (its back face); exiled if it would die" % def.back_face.name, {"mode": "disturb"}))
		if kw.has("harmonize"):
			out.append(_opt("Harmonize %s" % str(kw.harmonize), "Tap a creature to reduce it by that creature's power; exiled afterwards", {"mode": "harmonize"}))
		if kw.has("mayhem") and obj.discarded_turn == engine.state.turn_number:
			out.append(_opt("Mayhem %s" % (str(kw.mayhem) if not (kw.mayhem is bool) else def.mana_cost), "You discarded it this turn", {"mode": "mayhem"}))

		if kw.has("flashback"):
			## ("Flashback—{3}{R}, Remove X loyalty counters from among planeswalkers you control": X is named with it)
			var names_x: bool = ((kw.get("paid", {}) as Dictionary).get("flashback", {}) as Dictionary).get("parts", []).any(func(alts: Array) -> bool:
				return alts.any(func(c: Dictionary) -> bool: return str(c.get("n", "")) == "X"))
			if not names_x:
				out.append(_opt("Flashback %s" % _ct(kw, "flashback"), "Exiled afterwards", {"mode": "flashback"}))
			for fx in (x_choices(pid, obj, {"mode": "flashback"}) if names_x else []):
				out.append(_opt("Flashback %s, X = %d" % [_ct(kw, "flashback"), fx], "Exiled afterwards", {"mode": "flashback", "x": fx}))

		if kw.has("escape"):
			out.append(_opt("Escape %s" % str(kw.escape.cost), "Exile %d other cards from your graveyard" % int(kw.escape.n) if not (kw.escape as Dictionary).has("types") \
				else "Exile other cards from your graveyard with %d card types among them" % int(kw.escape.types), {"mode": "escape"}))
		if kw.has("retrace"):
			out.append(_opt("Retrace", "Discard a land card in addition to the mana cost", {"mode": "retrace"}))
		if kw.has("sneak") and sneaks_from_yard(pid, obj):
			out.append(_opt("Sneak %s" % _ct(kw, "sneak"), "Return an unblocked attacker; it enters tapped and attacking", {"mode": "sneak"}))
	return out


## "You may cast creature spells from your graveyard using their sneak abilities." (static `yard_sneak`, Ninja Teen)
func sneaks_from_yard(pid: int, obj: GameObject) -> bool:
	return obj.zone == EngineEnums.ZoneId.GRAVEYARD and engine.yard_is(pid, obj) and RulesEngine.RuleWords.standing(engine.state, "yard_sneak").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id == pid and engine.layers.condition_met(engine.state, p[0], (p[1] as Dictionary).get("condition", {})) \
			and Query._matches(obj, p[0], (p[1] as Dictionary)["yard_sneak"]))


## The top card of `pid`'s library when it can be plotted from there ("You may plot nonland cards from the top of your library."), else null.
func plots_from_top(pid: int) -> GameObject:
	if not RulesEngine.RuleWords.standing(engine.state, "plot_top").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
		return null
	var pile := _zone_ids(EngineEnums.ZoneId.LIBRARY, pid)
	var top := _obj(int(pile[0])) if not pile.is_empty() else null
	return top if top != null and _def(top) != null and not _def(top).is_land() and kw_of(top).has("plot") else null


## A card in the graveyard that may be cast for its normal cost because another effect permitted it for this turn (Zul Ashur). Nonland cards
## only. (Its own "You may cast ~ from your graveyard as long as you control a Zombie": OwnCasts.)
func _may_cast_from_graveyard(obj: GameObject, def: CardDefinition, pid: int = -1) -> bool:
	if def.is_land():
		return false
	if int(obj.marks.get("graveyard_cast_turn", -1)) == engine.state.turn_number:
		return true
	## "You may cast creature spells from your graveyard." on a permanent its owner controls.
	return engine.can_play_from_graveyard(obj.owner_id if pid < 0 else pid, obj)


## The greatest mana value of a commander `pid` owns on the battlefield or in the command zone.
func _commander_mv(pid: int) -> int:
	var best := 0
	for oid in engine.state.objects:
		var o: GameObject = engine.state.objects[oid]
		if o != null and o.is_commander and o.owner_id == pid and o.zone in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.COMMAND] and o.definition is CardDefinition:
			best = maxi(best, (o.definition as CardDefinition).cmc)
	return best


## "If you control a commander": one of your commanders is on the battlefield.
func _controls_commander(pid: int) -> bool:
	for coid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var co := _obj(int(coid))
		if co != null and co.controller_id == pid and co.is_commander:
			return true
	return false


## Cast options from hand for the keyword abilities with alternative or additional costs.
func _more_hand_options(pid: int, obj: GameObject, def: CardDefinition, kw: Dictionary, out: Array) -> void:
	var plain: Dictionary = out[0] if not out.is_empty() else _opt("Cast", def.mana_cost, {})
	var simple := {
		"evoke": ["Evoke %s", "It's sacrificed as it enters (its enters abilities still happen)"],
		"blitz": ["Blitz %s", "Haste and \"when it dies, draw a card\"; sacrificed at the end step"],
		"overload": ["Overload %s", "Every \"target\" becomes \"each\""],
		"surge": ["Surge %s", "You cast another spell this turn"],
		"spectacle": ["Spectacle %s", "An opponent lost life this turn"],
		"freerunning": ["Freerunning %s", "An Assassin or your commander dealt combat damage this turn"],
		"warp": ["Warp %s", "Exiled at the end step; you can cast it again from exile later"],
		"cleave": ["Cleave %s", "Without the words in square brackets"],
		"mutate": ["Mutate %s", "Merge it with a non-Human creature you own"],
		"bestow": ["Bestow %s", "An Aura giving its bonus; a creature again if that creature leaves"],
		"web_slinging": ["Web-slinging %s", "Also return a tapped creature you control to your hand"],
		"more_than_meets_the_eye": ["More Than Meets the Eye %s", "Cast it converted (its back face)"],
		"sneak": ["Sneak %s", "Return an unblocked attacker; it enters tapped and attacking"],
	}
	for key in simple.keys():
		if kw.has(key):
			var cost_text := str((kw[key] as Dictionary).cost if kw[key] is Dictionary else _ct(kw, key))
			out.append(_opt(str(simple[key][0]) % cost_text, str(simple[key][1]), {"mode": key}))
	if kw.has("prototype"):
		out.append(_opt("Prototype %s (%s/%s)" % [str(kw.prototype.cost), str(kw.prototype.p), str(kw.prototype.t)], "The smaller version", {"mode": "prototype"}))
	if kw.has("awaken"):
		out.append(_opt("Awaken %d — %s" % [int(kw.awaken.n), str(kw.awaken.cost)], "Also a land you control becomes a 0/0 haste Elemental with %d +1/+1 counters" % int(kw.awaken.n), {"mode": "awaken"}))
	if kw.has("offering"):
		out.append(_opt("%s offering" % str(kw.offering).capitalize(), "Sacrifice a %s: costs that much less; any time you could cast an instant" % str(kw.offering).capitalize(), {"mode": "offering"}))
	if kw.has("free_commander") and _controls_commander(pid):
		out.append(_opt("Cast without paying its mana cost", "You control a commander", {"mode": "free_commander"}))
	if kw.has("alt_tap"):
		out.append(_opt("Pay %s and tap %d creatures with %s" % [str(kw.alt_tap.cost), int(kw.alt_tap.n), str(kw.alt_tap.keyword)], "Instead of its mana cost", {"mode": "alt_tap"}))
	var alts: Array = kw.get("alt_cost", [])
	for ai in alts.size():
		var aex := {"mode": "alt_cost", "alt_idx": ai}
		if bool(plan(pid, obj, aex).ok):
			var atext := str((alts[ai] as Dictionary).text)
			## (mana symbols are written in capitals)
			for sym in RegEx.create_from_string("\\{[^}]+\\}").search_all(atext):
				atext = atext.replace(sym.get_string(), sym.get_string().to_upper())
			out.append(_opt("Cast without paying its mana cost" if atext == "nothing" else "Cast: %s" % atext, "Instead of its mana cost", aex))
	## Force of Will: one option per card that could be exiled, so the player picks which.
	if kw.has("alt_pitch") and not (bool(kw.alt_pitch.not_your_turn) and engine.state.active_player_id == pid):
		for pid_card in _pitchable(pid, obj, str(kw.alt_pitch.color)):
			var pname := _def(_obj(int(pid_card))).name if _def(_obj(int(pid_card))) != null else "a card"
			var plife := int(kw.alt_pitch.life)
			out.append(_opt("Exile %s%s instead of paying" % [pname, (" and pay %d life" % plife) if plife > 0 else ""], "Instead of its mana cost", {"mode": "alt_pitch", "pitch_id": int(pid_card)}))

	## Additional costs: each adds an option on top of the plain cast.
	var adds := {
		"buyback": ["with buyback %s", "Returns to your hand as it resolves"],
		"entwine": ["entwined %s", "Choose all modes"],
		"offspring": ["with offspring %s", "A 1/1 token copy as it enters"],
		"sticker_kicker": ["with sticker kicker %s", "You get a ticket, then you may put a sticker on it"],
		"conspire": ["and conspire", "Tap two untapped creatures sharing a color with it: copy it"],
		"bargain": ["bargained", "Sacrifice an artifact, enchantment or token"],
		"casualty": ["with casualty %s", "Sacrifice a creature with power %s or more: copy it"],
		"teamwork": ["with teamwork %s", "Tap creatures with total power %s or more"],
		"collect_evidence": ["collecting evidence %s", "Exile cards with total mana value %s or more from your graveyard"],
	}
	for key2 in adds.keys():
		if kw.has(key2):
			var v := _ct(kw, key2)
			var ex := (plain.extra as Dictionary).duplicate()
			ex["evidence" if key2 == "collect_evidence" else key2] = true
			out.append(_opt("Cast %s" % (str(adds[key2][0]).replace("%s", v)), str(adds[key2][1]).replace("%s", v), ex))
	if _can_feed(pid, obj):
		for more in [1, 2, 3, 4, 5, 6, 8, 10]:
			var fed := (plain.extra as Dictionary).duplicate()
			fed["fed"] = more
			out.append(_opt("Cast with %d more +1/+1 counter%s" % [more, "" if more == 1 else "s"], "+{%d}" % more, fed))
	for key3 in ["replicate", "squad"]:
		if kw.has(key3):
			for n in [1, 2, 3]:
				out.append(_opt("Cast with %s ×%d" % [key3, n], "%s each" % _ct(kw, key3).trim_prefix("— "), {key3: n}))
	## Spree / tiered: the modes chosen now, each paying its extra cost.
	if kw.has("spree") or kw.has("tiered"):
		var costs := _mode_costs(def)
		var texts := _mode_texts(def)
		out.clear()
		if kw.has("tiered"):
			for i in costs.size():
				out.append(_opt("Cast: %s" % _short(str(texts[i])), "+%s" % str(costs[i]), {"modes": [i]}))
		else:
			var n_modes := costs.size()
			for mask in range(1, 1 << n_modes):
				var picks: Array = []
				var parts: PackedStringArray = []
				for j in n_modes:
					if mask & (1 << j):
						picks.append(j)
						parts.append(str(costs[j]))
				out.append(_opt("Spree: modes %s" % ", ".join(PackedStringArray(picks.map(func(x): return str(int(x) + 1)))), "+" + " +".join(parts), {"modes": picks}))
	## Splice onto Arcane: each splice card in hand that fits adds an option.
	if def.is_instant() or def.is_sorcery():
		for hid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
			var h := _obj(int(hid))
			if h == null or h.object_id == obj.object_id or _def(h) == null or not _def(h).kw().has("splice") or not _splice_fits(def, _def(h)):
				continue
			var stext := str(_def(h).kw().splice.cost)
			out.append(_opt("Cast and splice %s %s" % [_def(h).name, stext if stext != "" else _ct(_def(h).kw(), "splice")], "Adds its effects", {"splice": [int(hid)]}))


func _mode_texts(def: CardDefinition) -> Array:
	var out: Array = []
	for line in def.oracle_text.split("\n"):
		var priced := OracleIr.paid_mode(str(line))
		if not priced.is_empty():
			out.append(str(priced["text"]))
	return out


func _short(t: String) -> String:
	return t if t.length() <= 60 else t.substr(0, 57) + "..."


## Timing for a cast in a given mode (CR 601.3): offering and sneak let a card be cast when it otherwise couldn't;
## plotted cards are cast as a sorcery.
## "You may cast ~ as though it had flash if you pay {2} more to cast it.": the extra cost, "" if the card has no such ability.
## "You may cast ~ as though it had flash if ...": {x_max} / {teamwork} / {targets: query}, {} for a card that doesn't say so.
func _flash_if(def: CardDefinition) -> Dictionary:
	return static_of(def, "flash_if", {})


## What the card's own static ability says about `key`.
static func static_of(def: CardDefinition, key: String, none: Variant) -> Variant:
	for a in def.abilities if def != null else []:
		if a is Ability and (a as Ability).kind == &"STATIC" and not (a as Ability).unparsed and (a as Ability).static_spec.has(key):
			return (a as Ability).static_spec[key]
	return none


func flash_for(def: CardDefinition) -> String:
	if def == null:
		return ""
	for a in def.abilities:
		if a is Ability and (a as Ability).kind == &"STATIC" and not (a as Ability).unparsed and (a as Ability).static_spec.has("flash_cost"):
			return str((a as Ability).static_spec["flash_cost"])
	return ""


func timing_ok(pid: int, obj: GameObject, mode: String, extra: Dictionary = {}) -> bool:
	match mode:
		"offering":
			return true
		"flash_paid", "flash_if":
			## (any time you could cast an instant: you have priority, CR 702.8a)
			return not engine.state.players[pid].epic_locked and not split_second_active() and not engine.only_sorcery_times(pid)
		"sneak":
			return pid == engine.state.active_player_id and engine.state.step == EngineEnums.Step.DECLARE_BLOCKERS
		"plotted":
			return pid == engine.state.active_player_id and engine._is_main_phase() and engine._stack_empty()
	if engine.state.players[pid].epic_locked:
		return false
	if split_second_active():
		return false
	if engine.only_sorcery_times(pid) and not (pid == engine.state.active_player_id and engine._is_main_phase() and engine._stack_empty()):
		return false
	if bool(PlayEffects.allowed(engine, pid, obj).get("flash", false)):
		return true
	if mode == "own_cast" and extra.get("own_idx") is int and int(extra["own_idx"]) < OwnCasts.all(obj.definition as CardDefinition, obj).size() \
			and bool((OwnCasts.all(obj.definition as CardDefinition, obj)[int(extra["own_idx"])] as Dictionary).get("flash", false)):
		return true
	if mode == "own_cast" and extra.get("own_idx") is String and bool(OwnCasts.ZoneCasts.how(engine, pid, obj, str(extra["own_idx"])).get("flash", false)):
		return true
	return engine._timing_ok_to_cast(pid, obj)


## Split second (CR 702.61a): while a spell with it is on the stack, no spells or non-mana abilities.
func split_second_active() -> bool:
	for e in (engine.state.stack as MagicStack).entries:
		var se := e as StackEntry
		if se.kind != StackEntry.Kind.SPELL or se.object_id == 0:
			continue
		var o := _obj(se.object_id)
		if o != null and kw_of(o).has("split_second"):
			return true
		## "If ~ was kicked, it has split second."
		if o != null and o.definition is CardDefinition and (o.definition as CardDefinition).abilities.any(func(a: Variant) -> bool:
				return a is Ability and (a as Ability).static_spec.has("split_second_if") and engine.layers.condition_met(engine.state, o, (a as Ability).static_spec["split_second_if"])):
			return true
	return false


## Modes that cast a card from the graveyard, and from exile.
const GRAVEYARD_MODES := ["flashback", "escape", "retrace", "jump_start", "disturb", "harmonize", "mayhem", "aftermath", "graveyard_perm"]
const EXILE_MODES := ["foretold", "plotted", "warped", "airbent"]


## The cast options of `obj` that the player can actually pay for right now (mana colors, convoke, delve,
## Phyrexian life included). Empty means the table shows the card as not playable.
func affordable_options(pid: int, obj: GameObject) -> Array:
	var out: Array = []
	for o in cast_options(pid, obj):
		var od: Dictionary = o
		var turned: bool = engine.show_as(obj, od.extra)
		var pl := plan(pid, obj, od.extra)
		if bool(pl.ok) and afford(pid, obj, pl.cost, pl.get("tap_ids", [])):
			out.append(od)
		if turned:
			engine.show_front(obj)
	return out


## Whether this player may pay more mana for this card to have it enter with that many +1/+1 counters.
func _can_feed(pid: int, obj: GameObject) -> bool:
	return obj != null and RulesEngine.RuleWords.standing(engine.state, "feeds").any(func(p: Array) -> bool:
		return (p[0] as GameObject).controller_id == pid and Query._matches(obj, p[0], p[1]["feeds"]))


func _opt(label: String, detail: String, extra: Dictionary) -> Dictionary:
	return {"label": label, "detail": detail, "extra": extra}


## How many modes a modal spell has (its "•" lines).
func _mode_count(def: CardDefinition) -> int:
	var n := 0
	for line in def.oracle_text.split("\n"):
		if str(line).strip_edges().begins_with("•"):
			n += 1
	return n


func _gift_text(kind: String) -> String:
	match kind:
		"card":
			return "they draw a card"
		"extra card":
			return "they draw a card"
		_:
			return "they create a %s token" % kind.capitalize()


func _label(o: GameObject) -> String:
	var d := _def(o)
	return "face-down creature" if o.face_down else (d.name if d != null else "creature")


## Actions the player can take on `obj` besides a plain cast or its activated abilities.
func card_actions(pid: int, obj: GameObject) -> Array:
	var out: Array = []
	for a in special_actions(pid):
		var ga := a as GameAction
		if ga.object_id == obj.object_id:
			out.append({"label": str(ga.extra.get("label", "")), "detail": str(ga.extra.get("detail", "")), "special": ga})
	return out


# --- Paying the extra parts of a cast, and what a cast leaves on the spell -------------------------------

## Pays the non-mana parts of a plan (tapped convoke creatures, exiled delve/escape cards, the emerge victim,
## the retrace discard). Called as the spell goes on the stack.
func pay_extras(pid: int, plan_dict: Dictionary, covered: Dictionary) -> void:
	var from := engine.state.log.seq()
	_pay_extras(pid, plan_dict, covered)
	## ("If the sacrificed creature was a Goblin": what the additional costs used up, as it was)
	if int(plan_dict.get("waterbend", 0)) > 0 or bool(plan_dict.get("waterbend_x", false)):
		AbilityExecutor.HemEffects.NookEffects.bent(engine, pid, "WATERBENDS")
	var used: Array = AbilityExecutor.MoreEffects.moved(engine, from).filter(func(o: GameObject) -> bool: return not (covered.get("exile_ids", []) as Array).has(o.linked_from))
	for t in plan_dict.get("tap_ids", []):
		if _obj(int(t)) != null:
			used.append(_obj(int(t)))
	if not used.is_empty():
		plan_dict["tally_cost"] = used


func _pay_extras(pid: int, plan_dict: Dictionary, covered: Dictionary) -> void:
	for cid in covered.get("tap_ids", []):
		var c := _obj(int(cid))
		if c != null:
			c.tapped = true
	for eid in covered.get("exile_ids", []):
		if _obj(int(eid)) != null:
			var delved: GameObject = engine.state.zones.move(int(eid), EngineEnums.ZoneId.EXILE, pid)
			## (cards exiled for delve are "exiled with" what they paid for too: Murktide Regent)
			if delved != null:
				plan_dict["cost_exiled"] = (plan_dict.get("cost_exiled", []) as Array) + [delved.object_id]
	_note_cost(plan_dict)
	for xid in plan_dict.get("exile_ids", []):
		var xo := _obj(int(xid))
		if xo == null:
			continue
		var paid_with := (plan_dict.get("cost_exiles", []) as Array).has(int(xid))
		if paid_with:
			_note_paid(plan_dict, int(xid))
		var gone: GameObject = engine.state.zones.move(int(xid), EngineEnums.ZoneId.EXILE, xo.owner_id)
		## (what it escaped with is "exiled with" it: Skyway Robber)
		if gone != null and (paid_with or bool(plan_dict.get("escaping", false))):
			plan_dict["cost_exiled"] = (plan_dict.get("cost_exiled", []) as Array) + [gone.object_id]
	## "put a -1/-1 counter on a creature you control" / blight N as a cost.
	for ci in plan_dict.get("counter_ids", []):
		var co := _obj(int(ci[0]))
		if co != null and not engine.counters_prevented(co, "-1/-1"):
			engine.add_counters(co, "-1/-1", int(ci[1]))
	## "remove a counter from a creature you control" as a cost
	for pi in plan_dict.get("process_ids", []):
		var po := _obj(int(pi))
		if po != null:
			engine.state.zones.move(po.object_id, EngineEnums.ZoneId.GRAVEYARD, po.owner_id)
	for ui in plan_dict.get("uncounter_ids", []):
		var uo := _obj(int(ui))
		var un := CastCosts.one_counter(uo) if uo != null else ""
		if un != "":
			uo.counters[un] = int(uo.counters[un]) - 1
	for row in plan_dict.get("strip_ids", []):
		var bare := _obj(int(row[0]))
		if bare != null:
			## ("three counters from among creatures you control": any kind, the one it can best do without)
			var off := str(row[1]) if str(row[1]) != "*" else CastCosts.one_counter(bare)
			bare.counters[off] = maxi(0, int(bare.counters.get(off, 0)) - 1)
	var sac := int(plan_dict.get("sac_id", 0))
	if sac != 0 and _obj(sac) != null:
		## ("while casting a spell with emerge")
		if str(plan_dict.get("mode", "")) == "emerge":
			_obj(sac).marks["gone_for"] = "emerge"
		_note_sizes(plan_dict, _obj(sac))
		engine.state.zones.sacrifice(sac)
	var disc := int(plan_dict.get("discard_id", 0))
	if disc != 0 and _obj(disc) != null:
		_note_paid(plan_dict, disc)
		engine.discard_card(pid, disc)
	for d2 in plan_dict.get("discard_ids", []):
		if _obj(int(d2)) != null:
			_note_paid(plan_dict, int(d2))
			engine.discard_card(pid, int(d2))
	for t in plan_dict.get("tap_ids", []):
		if _obj(int(t)) != null:
			_obj(int(t)).tapped = true
	for sv in plan_dict.get("sac_ids", []):
		var so := _obj(int(sv))
		if so != null:
			_note_paid(plan_dict, so.object_id)
			_note_sizes(plan_dict, so)
			engine.state.zones.sacrifice(so.object_id)
	for rid in plan_dict.get("return_ids", []):
		var ro := _obj(int(rid))
		if ro != null:
			if engine.state.combat is CombatState:
				(engine.state.combat as CombatState).attacker_ids.erase(ro.object_id)
			plan_dict["returned_mv"] = RulesEngine.mana_value(ro)
			engine.state.zones.move(ro.object_id, EngineEnums.ZoneId.HAND, ro.owner_id)
	engine.state.players[pid].spend_energy(int(plan_dict.get("energy", 0)))
	## "you may have an opponent gain 3 life"
	if int(plan_dict.get("opp_gain", 0)) > 0:
		for og in engine.state.players:
			if og.player_id != pid and not og.lost:
				engine.gain_life(og.player_id, int(plan_dict["opp_gain"]))
	## Life paid as an additional cost ("As an additional cost to cast this spell, pay 3 life / pay X life"): it's lost (CR 119.4).
	var life_cost := int(plan_dict.get("life", 0))
	if life_cost > 0:
		var lost: int = engine.life_to_lose(pid, life_cost)
		engine.state.players[pid].life -= lost
		engine.state.log.append(EngineEnums.EventType.LIFE_CHANGE, pid, {to_player = pid, amount = lost, gain = false})
		Events.tell(engine, "EV_PAID_LIFE", {"player": pid, "n": life_cost})


## What was discarded or sacrificed as an additional cost, by type line, so "if the discarded card wasn't a land" can be
## answered after the card is gone.
func _card_types(object_id: int) -> Array:
	var d := _def(_obj(object_id)) if _obj(object_id) != null else null
	return ["artifact", "battle", "creature", "enchantment", "instant", "kindred", "land", "planeswalker", "sorcery"].filter(func(t: String) -> bool:
		return d != null and d.type_line.to_lower().get_slice("—", 0).contains(t))


func _note_paid(plan_dict: Dictionary, object_id: int) -> void:
	var o := _obj(object_id)
	var d := _def(o) if o != null else null
	if d == null:
		return
	var paid: Array = plan_dict.get("paid_types", [])
	paid.append(d.type_line)
	plan_dict["paid_types"] = paid
	if o.zone == EngineEnums.ZoneId.HAND:
		plan_dict["discarded_mv"] = int(plan_dict.get("discarded_mv", 0)) + d.cmc


## What a printed additional cost used, as it was right before it was paid (CR 608.2h): how many cards, and their total power, toughness
## and mana value ("the revealed card's mana value", "the total power of the sacrificed creatures"). Kept on the spell as marks.cost.
func _note_cost(plan_dict: Dictionary) -> void:
	if not bool(plan_dict.get("cost_paid", false)):
		return
	var info := {"kind": str(plan_dict.get("cost_kind", "")), "n": int(plan_dict.get("cost_n", 0)), "power": 0, "toughness": 0, "mv": 0}
	## (how often each part was paid, the creature type that was named)
	for k in [["add_ns", "ns"], ["cost_word", "word"]]:
		if plan_dict.has(k[0]):
			info[k[1]] = plan_dict[k[0]]
	for id in plan_dict.get("cost_ids", []):
		var o := _obj(int(id))
		if o == null or _def(o) == null:
			continue
		info.power += engine.power_of(o)
		info.toughness += engine.toughness_of(o)
		info.mv += _def(o).cmc
		if info.kind in ["reveal", "behold", "return", "tap", "choose"]:
			_note_paid(plan_dict, int(id))
		if info.kind == "choose":
			(info.get_or_add("chosen", []) as Array).append(int(id))
		if info.kind in ["reveal", "behold"] and o.zone == EngineEnums.ZoneId.HAND:
			engine.state.log.append(EngineEnums.EventType.NOTE, o.owner_id, {text = "Reveals %s to pay for the spell." % _def(o).name})
	plan_dict["cost_info"] = info


## "Fling deals damage equal to the sacrificed creature's power" / "... gain life equal to its toughness": as it was sacrificed.
func _note_sizes(plan_dict: Dictionary, o: GameObject) -> void:
	plan_dict["sacrificed_power"] = int(plan_dict.get("sacrificed_power", 0)) + engine.power_of(o)
	plan_dict["sacrificed_toughness"] = int(plan_dict.get("sacrificed_toughness", 0)) + engine.toughness_of(o)
	plan_dict["sacrificed_mv"] = int(plan_dict.get("sacrificed_mv", 0)) + ((o.definition as CardDefinition).cmc if o.definition is CardDefinition else 0)


## Marks the spell object with how it was cast (kicked, flashback, ...). The permanent keeps these.
func mark_cast(spell: GameObject, plan_dict: Dictionary) -> void:
	if spell == null:
		return
	spell.kicked = int(plan_dict.get("kicks", 0))
	## "The next time you cast an instant or sorcery spell from your hand this turn, put that card into your hand ... as it resolves."
	if not engine.state.rebuys.is_empty() and int(plan_dict.get("from_zone", -1)) == EngineEnums.ZoneId.HAND:
		var waits := engine.state.rebuys.filter(func(b: Dictionary) -> bool: return int(b.pid) == spell.controller_id and int(b.turn) == engine.state.turn_number and Query._matches(spell, spell, b.query))
		if not waits.is_empty():
			spell.marks["back_to_hand"] = true
			engine.state.rebuys = engine.state.rebuys.filter(func(b: Dictionary) -> bool: return not waits.has(b))
	## ("... where X is the sacrificed creature's toughness", asked by the permanent's own abilities later)
	if plan_dict.has("sacrificed_power"):
		spell.marks["sac_sizes"] = {"sacrificed_power": int(plan_dict["sacrificed_power"]), "sacrificed_toughness": int(plan_dict.get("sacrificed_toughness", 0)),
			"sacrificed_mv": int(plan_dict.get("sacrificed_mv", 0))}
	if plan_dict.has("kick_paid"):
		spell.marks["kick_paid"] = plan_dict["kick_paid"]
	if int(plan_dict.get("from_zone", EngineEnums.ZoneId.HAND)) != EngineEnums.ZoneId.HAND:
		engine.note_fact(spell.controller_id, "from_elsewhere")
	PlayEffects.used(plan_dict.get("permit", {}), spell)
	OwnCasts.mark(spell, plan_dict)
	if str((plan_dict.get("own_cast", {}) as Dictionary).get("permit", "")) != "":
		OwnCasts.ZoneCasts.cast_with(engine, spell.controller_id, spell, plan_dict["own_cast"])
	spell.marks["paid_types"] = plan_dict.get("paid_types", [])
	if plan_dict.has("discarded_mv"):
		spell.marks["discarded_mv"] = int(plan_dict["discarded_mv"])
	if plan_dict.has("returned_mv"):
		spell.marks["returned_mv"] = int(plan_dict["returned_mv"])
	if plan_dict.has("masked"):
		spell.marks["masked"] = true
	if plan_dict.has("helper"):
		engine.state.helpers[spell.object_id] = int(plan_dict["helper"])
	if int(plan_dict.get("waterbend", 0)) > 0:
		spell.marks["extra_paid"] = true
	if plan_dict.has("cost_info"):
		spell.marks["cost"] = plan_dict["cost_info"]
	if plan_dict.has("cost_exiled"):
		spell.marks["cost_exiled"] = plan_dict["cost_exiled"]
	## "If you revealed a Dragon card or controlled a Dragon as you cast ~": what was on the battlefield counts too.
	if _def(spell) != null and _def(spell).kw().has("add_cost"):
		var shown: Dictionary = _def(spell).kw().add_cost.parts[0][0]
		if str(shown.kind) == "reveal":
			for rid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
				var ro := _obj(int(rid))
				if ro != null and ro.controller_id == spell.controller_id and Query._matches(ro, spell, shown.query):
					spell.marks["cost_had"] = true
	spell.cast_from = int(plan_dict.get("from_zone", -1))
	spell.cast_mode = str(plan_dict.get("mode", ""))
	spell.face_down = bool(plan_dict.get("face_down", false))
	spell.gift_promised = bool(plan_dict.get("gift", false))
	spell.x_paid = int(plan_dict.get("x", 0))
	var m := spell.cast_mode
	for flag in ["evoke", "blitz", "warp", "prototype", "cleave", "disturb", "sneak", "mutate", "bestow", "awaken", "harmonize", "jump_start", "aftermath", "more_than_meets_the_eye"]:
		if m == flag:
			spell.marks[{"evoke": "evoked", "blitz": "blitzed", "warp": "warped", "prototype": "prototyped", "cleave": "cleaved",
				"disturb": "disturbed", "sneak": "sneaked", "mutate": "mutating", "bestow": "bestowing", "awaken": "awakening",
				"harmonize": "harmonized", "jump_start": "jump-started", "aftermath": "aftermath", "more_than_meets_the_eye": "converted"}[flag]] = true
	if plan_dict.has("casualty_power"):
		spell.marks["casualty_power"] = int(plan_dict["casualty_power"])
	for k in ["buyback", "entwine", "offspring", "sticker_kicker", "conspire", "casualty", "bargain", "teamwork", "evidence"]:
		if bool(plan_dict.get(k, false)):
			spell.marks[{"buyback": "buyback", "entwine": "entwined", "offspring": "offspring paid", "sticker_kicker": "sticker kicked", "conspire": "conspired",
				"casualty": "casualty", "bargain": "bargained", "teamwork": "teamwork", "evidence": "evidence collected"}[k]] = true
			if k == "evidence":
				Events.did(engine, spell.controller_id, "evidence")
	if m in ["prowl", "surge", "spectacle", "madness", "freerunning", "sneak", "dash", "evoke", "blitz", "escape", "foretold", "own_cast"]:
		spell.marks["paid_mode"] = m
	## ("if you cast this spell during your main phase": addendum)
	if engine.state.active_player_id == spell.controller_id and engine.state.phase in [EngineEnums.Phase.MAIN_1, EngineEnums.Phase.MAIN_2]:
		spell.marks["main_phase_cast"] = true
	if int(plan_dict.get("squad", 0)) > 0:
		spell.marks["squad"] = int(plan_dict.squad)
	if int(plan_dict.get("fed", 0)) > 0:
		(spell.marks.get_or_add("enter_with", []) as Array).append({"name": "+1/+1", "n": int(plan_dict["fed"])})
	if int(plan_dict.get("replicate", 0)) > 0:
		spell.marks["replicate"] = int(plan_dict.replicate)
	if plan_dict.has("modes"):
		spell.marks["modes"] = plan_dict.modes
	if plan_dict.has("splice"):
		spell.marks["splice"] = plan_dict.splice
	if plan_dict.has("sneak_defender"):
		spell.marks["sneak_defender"] = int(plan_dict.sneak_defender)
		spell.marks["sneak_at"] = int(plan_dict.get("sneak_at", 0))
	## Disturb and "converted" casts are the back face (CR 702.146a, 702.162a); halves cast their half (CR 709.3).
	var d := _def(spell)
	if d != null and m in ["disturb", "more_than_meets_the_eye", "siege"] and d.back_face != null:
		spell.front_def = d
		spell.definition = d.back_face
		if m == "disturb":
			spell.marks["exile instead of graveyard"] = true
	if d != null and m == "prototype":
		spell.definition = d.as_prototype()
	if d != null and (m == "aftermath" or m == "adventure" or m == "half") and d.other_half != null:
		spell.front_def = d
		spell.definition = d.other_half
	elif d != null and d.is_split and d.other_half != null and m != "fuse":
		spell.front_def = d
		spell.definition = d.first_half()
	if m in ["flashback", "jump_start", "aftermath", "harmonize"]:
		spell.marks["exile instead of graveyard"] = true
	if plan_dict.get("variant_def") is CardDefinition and d != null:
		spell.front_def = d
		spell.definition = plan_dict["variant_def"]
		spell.marks["overloaded" if m == "overload" else "cleaved"] = true
	if plan_dict.get("worded_def") is CardDefinition and d != null:
		if spell.front_def == null:
			spell.front_def = d
		spell.definition = plan_dict["worded_def"]
	if spell.cast_mode == "dash":
		spell.dashed = true
	if spell.cast_mode == "suspend":
		spell.granted_haste = true


# --- Permanent spells cast with an alternative or additional cost ---------------------------------------

## What a permanent spell cast a special way does as it lands (CR 702.74 evoke, 702.152 blitz, 702.185 warp,
## 702.175 offspring, 702.157 squad, sneak, 702.103 bestow, 702.162 more than meets the eye).
func after_permanent_landed(o: GameObject) -> void:
	if o == null or o.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var pid := o.controller_id
	Rooms.landed(engine, o)
	OwnCasts.ZoneCasts.landed(engine, o)
	## Compleated (CR 702.150a): it enters with two fewer loyalty counters for each Phyrexian symbol paid with life.
	## (at most its own: the {U} a Defiler lets you pay with life isn't one of them)
	var paid_life := mini(int(o.marks.get("phyrexian_life", 0)), _def(o).mana_cost.count("/P}") if _def(o) != null else 0)
	if paid_life > 0 and _def(o) != null and _def(o).kw().has("compleated") and o.counters.has("loyalty"):
		o.counters["loyalty"] = maxi(0, int(o.counters["loyalty"]) - paid_life)
	## Evoke: "When it enters, if its evoke cost was paid, its controller sacrifices it."
	if bool(o.marks.get("evoked", false)):
		var sfx := AbilityEffect.new()
		sfx.kind = &"SAC_SELF"
		engine.put_synthetic(o, pid, [sfx], {})
	if bool(o.marks.get("blitzed", false)):
		o.granted_haste = true
		o.sacrifice_at_end = true
	if bool(o.marks.get("offspring paid", false)):
		var ofx := AbilityEffect.new()
		ofx.kind = &"OFFSPRING_COPY"
		engine.put_synthetic(o, pid, [ofx], {})
	if int(o.marks.get("squad", 0)) > 0:
		var qfx := AbilityEffect.new()
		qfx.kind = &"SQUAD_COPIES"
		qfx.params = {"n": int(o.marks["squad"])}
		engine.put_synthetic(o, pid, [qfx], {"n": int(o.marks["squad"])})
	## Sneak: enters tapped and attacking the player the returned creature was attacking.
	if bool(o.marks.get("sneaked", false)) and engine.state.combat is CombatState and _is_creature(o):
		var cs := engine.state.combat as CombatState
		o.tapped = true
		cs.attacker_ids.append(o.object_id)
		cs.defenders[o.object_id] = int(o.marks.get("sneak_defender", cs.defending_player_id))
		if int(o.marks.get("sneak_at", 0)) != 0:
			cs.attacked[o.object_id] = int(o.marks["sneak_at"])
	## Bestow: it enters attached to a creature you control, as an Aura (no creature: it's a creature).
	if bool(o.marks.get("bestowing", false)):
		var best := -1
		var best_p := -1000
		for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
			var c := _obj(int(oid))
			if c == null or c.object_id == o.object_id or c.controller_id != pid or not _is_creature(c):
				continue
			if engine.power_of(c) > best_p:
				best_p = engine.power_of(c)
				best = c.object_id
		if best > 0:
			o.bestowed = true
			o.attached_to = best



## Mutate (CR 702.140): a mutating creature spell whose target is still a non-Human creature its owner owns merges
## with it (on top) instead of entering. Returns false when it enters on its own (CR 702.140b).
func mutate_onto(spell: GameObject) -> bool:
	if spell == null or not bool(spell.marks.get("mutating", false)):
		return false
	var host: GameObject = null
	var best_p := -1000
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var c := _obj(int(oid))
		if c == null or c.owner_id != spell.owner_id or not _is_creature(c) or c.face_down:
			continue
		if _def(c) == null or _def(c).type_line.contains("Human"):
			continue
		if engine.power_of(c) > best_p:
			best_p = engine.power_of(c)
			host = c
	if host == null:
		return false
	var top := _def(spell)
	var under := _def(host)
	var merged := top.copy_def()
	var have := {}
	for a in merged.abilities:
		have[(a as Ability).ability_id] = true
	for a in under.abilities:
		if not have.has((a as Ability).ability_id):
			merged.abilities.append(a)
	for k in under.keywords:
		if not merged.keywords.has(k):
			merged.keywords.append(k)
	host.merged.append(host.front_def if host.front_def != null else under)
	host.front_def = top
	host.definition = merged
	var st := engine.state
	var stack_zone: Zone = st.zones.get_zone(EngineEnums.ZoneId.STACK)
	if stack_zone != null:
		stack_zone.object_ids.erase(spell.object_id)
	st.objects.erase(spell.object_id)
	st.log.append(EngineEnums.EventType.ZONE_CHANGE, host.controller_id, {from_id = spell.object_id, to_id = host.object_id, from_zone = EngineEnums.ZoneId.STACK, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = spell.object_id})
	if engine.triggers != null:
		engine.triggers.fire_object_event(engine, "MUTATES", host, {player_id = host.controller_id})
	return true


## The text a spell has when cast with overload ("target" becomes "each", CR 702.96b) or cleave (the words in
## square brackets are removed, CR 702.148b), read into a definition of its own; null for other casts.
static func variant_def(def: CardDefinition, mode: String) -> CardDefinition:
	if def != null and mode == "siege":
		return def.back_face
	if def == null or mode != "cleave":
		return null
	var lines: Array = []
	for raw in def.oracle_text.split("\n"):
		var line := str(raw)
		var low := line.to_lower()
		if low.begins_with("overload ") or low.begins_with("cleave "):
			continue
		if mode == "overload":
			line = line.replace("any number of target ", "each ").replace("up to one target ", "each ").replace("target ", "each ").replace("Target ", "Each ")
		else:
			var re := RegEx.create_from_string("\\s*\\[[^\\]]*\\]")
			line = re.sub(line, "", true).replace("  ", " ")
		lines.append(line)
	var v := def.copy_def()
	v.oracle_text = "\n".join(PackedStringArray(lines))
	var abs := OracleIr.translate(v)
	if abs.is_empty():
		return null
	v.abilities = abs
	return v


## Where a resolved instant or sorcery goes: exile for flashback, rebound's exile, else the graveyard.
func resolved_destination(obj: GameObject) -> int:
	if obj.cast_mode == "flashback" or bool(obj.marks.get("exile instead of graveyard", false)):
		return EngineEnums.ZoneId.EXILE
	## Buyback (CR 702.27a): back to its owner's hand. An adventure goes on an adventure in exile (CR 715.4).
	if bool(obj.marks.get("buyback", false)) or bool(obj.marks.get("back_to_hand", false)):
		return EngineEnums.ZoneId.HAND
	if obj.cast_mode == "adventure":
		return EngineEnums.ZoneId.EXILE
	## "Then shuffle this card into its owner's library." (an Omen, CR 720.3d)
	if obj.cast_mode == "half" and _def(obj) != null and _def(obj).type_line.contains("Omen"):
		return EngineEnums.ZoneId.LIBRARY
	return EngineEnums.ZoneId.GRAVEYARD


## After a spell resolved into the graveyard/exile: queue its rebound.
func after_spell_resolved(obj_before: GameObject, moved: GameObject) -> void:
	if moved == null or obj_before == null:
		return
	if moved.zone == EngineEnums.ZoneId.GRAVEYARD and engine.triggers != null:
		engine.triggers.on_spell_to_graveyard(engine, moved)
	## "exile that spell instead of putting it into your graveyard as it resolves. If you do, it becomes plotted."
	if moved.zone == EngineEnums.ZoneId.EXILE and bool(obj_before.marks.get("plot_after", false)):
		moved.exile_cast = "plot"
		moved.plotted_turn = engine.state.turn_number
		moved.face_down = false
		if engine.triggers != null:
			engine.triggers.fire_object_event(engine, "PLOTTED", moved, {player_id = moved.owner_id, object_id = moved.object_id})
		return
	## On an adventure (CR 715.3d): for as long as it stays exiled, the player who cast it may cast it, but not as an Adventure again.
	if obj_before.cast_mode == "adventure" and moved.zone == EngineEnums.ZoneId.EXILE:
		(moved.marks.get_or_add("permits", []) as Array).append({"pid": obj_before.controller_id, "until": "EXILED", "turn": engine.state.turn_number, "source": 0,
			"holder": obj_before.controller_id, "cast_only": true, "not_as": "adventure"})
	## (CR 702.88a: only a spell cast from its owner's hand)
	if _def(obj_before) == null or obj_before.cast_from != EngineEnums.ZoneId.HAND or not kw_of(obj_before).has("rebound"):
		return
	if obj_before.cast_mode != "" and obj_before.cast_mode != "rebound_none":
		return
	if moved.zone == EngineEnums.ZoneId.GRAVEYARD:
		var ex: GameObject = engine.state.zones.move(moved.object_id, EngineEnums.ZoneId.EXILE, moved.owner_id)
		if ex != null:
			engine.state.rebound_queue.append({"owner": ex.owner_id, "object_id": ex.object_id, "turn": engine.state.turn_number})


# --- Casting right now, outside normal priority (madness, miracle, suspend, rebound) ------------------

## Casts `object_id` for `pid`, paying its plan cost with auto-tapped mana (or nothing when `free`).
## Targets are picked automatically. False when it can't be cast or paid; the card stays where it was.
## `extra.targets`: the targets, already chosen (PlayEffects.cast_asking); without them a person chooses as the spell resolves.
func cast_now(pid: int, object_id: int, extra: Dictionary, free: bool = false) -> bool:
	var obj := _obj(object_id)
	if obj == null:
		return false
	## (a card another player owns: "target creature you control" is about who casts it)
	var was := obj.controller_id
	obj.controller_id = pid
	var turned := engine.show_as(obj, extra)
	## (as something resolves isn't a time you could cast a sorcery)
	var cast := not engine._cast_forbidden(obj) and not engine.only_sorcery_times(pid) and _cast_now(pid, object_id, extra, free)
	if not cast and _obj(object_id) == obj:
		obj.controller_id = was
		if turned:
			engine.show_front(obj)
	return cast


## The target slots of a spell cast by the plan `pl`, every group opened up. (with no cost paid X is 0, CR 107.3b)
func open_slots(obj: GameObject, def: CardDefinition, pl: Dictionary) -> Array:
	engine.paid_ns = pl.get("add_ns", [])
	return TargetingManager.TargetGroups.open(cast_slots(def, pl), func(n: Variant) -> int:
		return int(pl.get("x", 0)) if n is Dictionary and str((n as Dictionary).get("expr", "")) == "X" else engine.amount_now(obj, n), int(pl.get("kicks", 0)), pl)


func _cast_now(pid: int, object_id: int, extra: Dictionary, free: bool) -> bool:
	var obj := _obj(object_id)
	var def := _def(obj)
	if def == null:
		return false
	var base := (engine.state.stack as MagicStack).size()
	## (epic, CR 702.50b: no spells at all for the rest of the game)
	if pid >= 0 and pid < engine.state.players.size() and engine.state.players[pid].epic_locked:
		return false
	## (without paying its mana cost, X is 0: CR 107.3b)
	if free and def.mana_cost.contains("{X}") and not extra.has("x"):
		extra = extra.duplicate()
		extra["x"] = 0
	var pl := plan(pid, obj, extra)
	if not bool(pl.ok):
		return false
	## CR 118.9d: additional costs are still paid for a spell cast without paying its mana cost. Without the mana for one that offers
	## something else ("sacrifice a creature or pay {3}{B}"), the something else.
	if free and pl.has("cost_mana"):
		if engine._can_afford_plain(pid, pl.cost_mana):
			engine.pay_now(pid, pl.cost_mana)
		else:
			var other := extra.duplicate()
			other["or_pay_alt"] = true
			pl = plan(pid, obj, other)
			if not bool(pl.ok) or pl.has("cost_mana"):
				return false
	var variant := variant_def(def, str(pl.get("mode", "")))
	if variant != null:
		pl["variant_def"] = variant
		def = variant
	def = cast_face(def, str(pl.get("mode", "")))
	var chosen: Array = extra.get("targets", [])
	var to_pick: Array = []
	var sp: Ability = def.spell_ability()
	var slots := open_slots(obj, def, pl)
	if not slots.is_empty() and engine.targeting != null and str(pl.get("mode", "")) != "overload" and not extra.has("targets"):
		var hostile := TargetingManager.effects_hostile(sp.effects) if sp != null else true
		for slot in slots:
			## (nobody to ask right now: a person's choice is made as the spell resolves, like a trigger's)
			if engine.interactive_seats.has(pid) and (bool((slot as Dictionary).get("optional", false)) or engine.targeting.legal_ids(engine, slot, object_id).size() > 1):
				to_pick.append({"slot": slot, "at": chosen.size()})
				chosen.append(TargetingManager.NO_TARGET)
				continue
			var tid := engine.targeting.auto_pick(engine, slot, object_id, pid, TargetingManager.slot_hostile(slot, hostile), chosen)
			if not engine.flag_first(pid, [tid], chosen, slots.slice(slots.find(slot) + 1), object_id, slot).has(tid) and tid >= 0:
				tid = int(engine.flag_first(pid, engine.targeting.legal_ids(engine, slot, object_id), chosen, [], object_id)[0])
			if tid < 0 and not bool((slot as Dictionary).get("optional", false)):
				return false
			chosen.append(tid)
	var covered := {}
	## (what was spent on the spell before this one says nothing about this one)
	var spent_pool: ManaPool = engine.mana.pool(pid) if engine.mana != null else null
	if spent_pool != null:
		spent_pool.reset_spent()
		spent_pool.wanted = engine._mana_asked(pid)
	if not free:
		var cost: ManaCost = pl.cost
		var life := 0
		if not cost.hybrid.is_empty():
			var pick := engine.resolve_hybrid(pid, cost)
			cost = pick.cost
			life = int(pick.life)
		if life > 0 and not engine.state.players[pid].can_pay(life):
			return false
		if not engine._can_afford_plain(pid, cost):
			covered = cover(pid, obj, cost)
			if not bool(covered.ok):
				return false
			cost = covered.cost
		if not engine.pay_now(pid, cost):
			return false
		engine.pay_life(pid, life)
	pay_extras(pid, pl, covered)
	var moved: GameObject = engine.state.zones.move(object_id, EngineEnums.ZoneId.STACK, pid)
	if moved == null:
		return false
	mark_cast(moved, pl)
	var entry: StackEntry = (engine.state.stack as MagicStack).push_spell(moved, pid, chosen, engine.state.next_stack_id, object_id)
	engine.state.next_stack_id += 1
	entry.ctx = {"kicked": moved.kicked, "mode": moved.cast_mode}
	if not to_pick.is_empty():
		entry.ctx["pick_slots"] = to_pick
	if not (moved.cast_mode in ["bestow", "mutate", "overload"]):
		entry.target_slots = slots.duplicate()
	engine._spell_extras(entry, moved, pl)
	engine.state.log.append(EngineEnums.EventType.SPELL_CAST, pid, {object_id = moved.object_id, stack_id = entry.stack_id})
	engine.state.passed_since_action.clear()
	engine._mark_uncounterable(pid, moved)
	if engine.triggers != null:
		engine.triggers.on_spell_cast(engine, moved, pid)
	(engine.state.stack as MagicStack).place_at(entry, base)
	return true


# --- Special actions: cycling, suspend, ninjutsu, turning face up, crew -----------------------------

func _special(pid: int, obj: GameObject, special: String, label: String, detail: String, more: Dictionary = {}) -> GameAction:
	var a := GameAction.new()
	a.kind = GameAction.Kind.SPECIAL
	a.player_id = pid
	a.object_id = obj.object_id
	a.extra = {"special": special, "label": label, "detail": detail}
	for k in more.keys():
		a.extra[k] = more[k]
	return a


func special_actions(pid: int) -> Array:
	var out: Array = []
	if engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY or int(engine.state.awaiting.get("player_id", -1)) != pid:
		return out
	## Assist (CR 702.132)
	for helped_id in _zone_ids(EngineEnums.ZoneId.HAND, pid) + _zone_ids(EngineEnums.ZoneId.COMMAND, pid):
		var with_help := _obj(int(helped_id))
		if with_help != null and not Gannet.helpers(engine, pid, with_help).is_empty():
			out.append(_special(pid, with_help, "assist", "Cast, asking for help", "Assist: another player may pay any of its generic mana"))
	## The companion (CR 702.139c, 116.2g): once, as a sorcery
	var friend := _obj(engine.state.players[pid].companion)
	if friend != null and pid == engine.state.active_player_id and engine._is_main_phase() and engine._stack_empty() and engine.can_afford(pid, _cost("{3}")):
		out.append(_special(pid, friend, "companion", "Put it into your hand {3}", "Your companion, from outside the game: once, as a sorcery"))
	for oid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
		var obj := _obj(int(oid))
		var def := _def(obj)
		if def == null:
			continue
		var kw := kw_of(obj)
		if kw.has("cycling") and RulesEngine.RuleWords.standing(engine.state, "no_cycling").is_empty():
			var ty := str(kw.cycling.type)
			var nm := "Cycling" if ty == "" else ("%scycling" % ty.capitalize())
			if free_key(pid, "cycling"):
				out.append(_special(pid, obj, "cycle", "%s {0}" % nm, "Discard this card: " + ("draw a card" if ty == "" else "search for a %s card" % ty), {}))
			for way in ([] if free_key(pid, "cycling") else CastCosts.ways(self, pid, obj, kw, "cycling", str(kw.cycling.cost))):
				out.append(_special(pid, obj, "cycle", "%s %s" % [nm, str(way.text)], "Discard this card: " + ("draw a card" if ty == "" else "search for a %s card" % ty), way.extra))
		if kw.has("suspend") and engine._timing_ok_to_cast(pid, obj):
			for sx in ([-1] if kw.suspend.n is int else range(1, _most_x(pid, str(kw.suspend.cost)) + 1)):
				if int(sx) > 0 or engine.can_afford(pid, _cost(str(kw.suspend.cost))):
					out.append(_special(pid, obj, "suspend", "Suspend %d — %s" % [int(kw.suspend.n) if int(sx) < 0 else int(sx), str(kw.suspend.cost)],
						"Exile with time counters; cast free when the last is removed", {"x": int(sx)}))
		## Reinforce (CR 702.77): discard this card to put counters on a creature, any time you could cast an instant.
		if kw.has("reinforce"):
			var rx := -1 if kw.reinforce.n is int else _most_x(pid, str(kw.reinforce.cost))
			if rx != 0 and engine.can_afford(pid, _x_cost(str(kw.reinforce.cost), rx)):
				var rn := int(kw.reinforce.n) if rx < 0 else rx
				for rid in engine.targeting.legal_ids(engine, CREATURE_SLOT, obj.object_id):
					if _obj(int(rid)) != null and out.size() < 60:
						out.append(_special(pid, obj, "reinforce", "Reinforce %d — %s" % [rn, _label(_obj(int(rid)))], "Discard this card, pay %s: %d +1/+1 counter%s" % [str(kw.reinforce.cost),
							rn, "" if rn == 1 else "s"], {"target_id": int(rid), "x": rx}))
		if kw.has("ninjutsu") and engine.can_afford(pid, _kcost(pid, obj, "ninjutsu", str(kw.ninjutsu))):
			for aid in _unblocked_attackers(pid):
				out.append(_special(pid, obj, "ninjutsu", "Ninjutsu %s (return %s)" % [str(kw.ninjutsu), _label(_obj(int(aid)))], "Put it onto the battlefield attacking", {"attacker_id": int(aid)}))
	## Commander ninjutsu (CR 702.49d): from the command zone, where commander tax doesn't count.
	for cid in _zone_ids(EngineEnums.ZoneId.COMMAND, pid):
		var co := _obj(int(cid))
		if co != null and _def(co) != null and bool(kw_of(co).get("commander_ninjutsu", false)) and engine.can_afford(pid, _kcost(pid, co, "ninjutsu", str(kw_of(co).ninjutsu))):
			for aid in _unblocked_attackers(pid):
				out.append(_special(pid, co, "ninjutsu", "Commander ninjutsu %s (return %s)" % [str(kw_of(co).ninjutsu), _label(_obj(int(aid)))], "Put it onto the battlefield attacking",
					{"attacker_id": int(aid)}))
	var sorcery_ok: bool = pid == engine.state.active_player_id and engine._is_main_phase() and engine._stack_empty()
	out.append_array(_more_specials(pid, sorcery_ok))
	## From the graveyard, as a sorcery: encore (CR 702.141), eternalize (CR 702.129), embalm (CR 702.128).
	if sorcery_ok:
		for gid in _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid):
			var g := _obj(int(gid))
			var gd := _def(g)
			if gd == null:
				continue
			var gk := kw_of(g)
			if gk.has("encore") and engine.can_afford(pid, _kcost(pid, g, "encore", str(gk.encore))):
				out.append(_special(pid, g, "encore", "Encore %s" % str(gk.encore), "Exile it: a token copy with haste attacks each opponent this turn, then is sacrificed"))
			if gk.has("eternalize"):
				for ew in CastCosts.ways(self, pid, g, gk, "eternalize", str(gk.eternalize)):
					out.append(_special(pid, g, "eternalize", "Eternalize %s" % str(ew.text), "Exile it: a 4/4 black Zombie token copy with no mana cost", ew.extra))
			if gk.has("embalm") and engine.can_afford(pid, _kcost(pid, g, "embalm", str(gk.embalm))):
				out.append(_special(pid, g, "embalm", "Embalm %s" % str(gk.embalm), "Exile it: a white Zombie token copy with no mana cost"))
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null or o.controller_id != pid:
			continue
		## "You may pay {G} to end this effect" (CR 116.2d): the Licid is a creature again, on nothing.
		if str(o.marks.get("as_aura", "")) != "" and engine.can_afford(pid, _cost(str(o.marks["as_aura"]))):
			out.append(_special(pid, o, "end_aura", "Stop being an Aura %s" % str(o.marks["as_aura"]), "It becomes a creature again"))
		## Unlock a door (CR 709.5e): any time its controller could cast a sorcery.
		if sorcery_ok:
			var open: Array = Rooms.doors(o)
			for i in open.size():
				if not bool(open[i]) and engine.can_afford_act(pid, Rooms.price(engine, o, i), "unlock"):
					out.append(_special(pid, o, "unlock", "Unlock %s %s" % [Rooms.half(Rooms.whole(o), i).name, Rooms.price(engine, o, i).to_text()],
						Rooms.half(Rooms.whole(o), i).oracle_text.get_slice("\n", 0), {"door": i}))
		if can_turn_up(o):
			for tway in CastCosts.ways(self, pid, o, _def(o).kw(), _morph_key(o), turn_up_cost(o)):
				out.append(_special(pid, o, "turn_up", "Turn face up %s" % str(tway.text), "Pay the morph or mana cost; a special action", tway.extra))
		var k2 := kw_of(o)
		if k2.has("crew") and bool(k2.get("crew_once", false)) and int(o.marks.get("crewed_turn", -1)) == engine.state.turn_number:
			continue
		if k2.has("crew") and not o.face_down and crew_creatures(pid, o, int(k2.crew)).size() > 0:
			out.append(_special(pid, o, "crew", "Crew %d" % int(k2.crew), "Tap untapped creatures with total power %d or more" % int(k2.crew)))
	return out


func _unblocked_attackers(pid: int) -> Array:
	var out: Array = []
	if engine.state.step != EngineEnums.Step.DECLARE_BLOCKERS or pid != engine.state.active_player_id:
		return out
	if not (engine.state.combat is CombatState):
		return out
	var cs := engine.state.combat as CombatState
	if not cs.blocks_declared:
		return out
	for aid in cs.attacker_ids:
		var b: Variant = cs.blockers.get(aid, [])
		var a := _obj(int(aid))
		if a != null and a.controller_id == pid and (b is Array and (b as Array).is_empty()):
			out.append(int(aid))
	return out


## {X} in a cost paid outside casting, with X named. x < 0: the cost has no X.
func _x_cost(text: String, x: int) -> ManaCost:
	var c := _cost(text)
	if x >= 0:
		c.generic += c.x * x
		c.x = 0
	return c


## The largest X the player can pay in such a cost (at most 10 choices are offered).
func _most_x(pid: int, text: String) -> int:
	var x := 0
	while x < 10 and engine.can_afford(pid, _x_cost(text, x + 1)):
		x += 1
	return x


## Which keyword turns a face-down permanent up ("" when it's its mana cost, or when nothing does).
func _morph_key(o: GameObject) -> String:
	for key in ["morph", "megamorph", "disguise"]:
		if _def(o) != null and _def(o).kw().has(key):
			return key
	return ""


## Turns a permanent face up, whatever does it (CR 708.7): "When ~ is turned face up" goes off (CR 708.8). A manifested card that isn't a
## permanent card stays face down (CR 701.40g).
## "As ~ is turned face up, put five +1/+1 counters on it.": it happens as it turns up, so nobody can respond (CR 708.8).
func _as_it_turns_up(obj: GameObject) -> void:
	does_at_once(obj, "AS_TURNED_UP")


## (and "As ~ transforms into ~, you get an emblem with ...": TRANSFORMED with `at_once`)
func does_at_once(obj: GameObject, on: String, about: Dictionary = {}) -> void:
	for a in _def(obj).abilities:
		var ab := a as Ability
		if ab == null or ab.kind != &"TRIGGERED" or str(ab.trigger.get("on", "")) != on or (on != "AS_TURNED_UP" and not bool(ab.trigger.get("at_once", false))):
			continue
		## (a person who has to choose something for it: as in turn_up_now, on top of the stack and done before anything else)
		if engine.interactive_seats.has(obj.controller_id) and ab.effects.any(func(fx: AbilityEffect) -> bool: return str(fx.kind) == "HUBRIS" or AbilityExecutor.DipperEffects.ASKS.has(str(fx.kind))):
			## (an Aura can't wait for the answer unattached, CR 704.5m: it's on an opponent till then)
			if str((ab.effects[0] as AbilityEffect).kind) == "ONTO_PLAYER":
				AbilityExecutor.AttachEffects.put_on(engine, obj, TargetingManager.PLAYER_ID_BASE + engine.next_opponent(obj.controller_id))
			engine.put_synthetic(obj, obj.controller_id, ab.effects, {"at_once": true, "back_to": engine.state.awaiting.get("player_id", engine.state.active_player_id)}.merged(about))
			continue
		var seen := StackEntry.new()
		seen.controller_id = obj.controller_id
		seen.source_id = obj.object_id
		seen.ctx = about.duplicate()
		for fx in ab.effects:
			engine.executor._apply(engine, seen, obj, fx)


func turn_up_now(obj: GameObject) -> void:
	if obj == null or not obj.face_down or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var line := (obj.definition as CardDefinition).type_line if obj.definition is CardDefinition else ""
	if line.contains("Instant") or line.contains("Sorcery") or RulesEngine.CombatRules.has(engine, obj, "no_turn_up"):
		return
	obj.face_down = false
	obj.ward_extra = ""
	obj.marks["turned_up_turn"] = engine.state.turn_number
	var doer := Events.acting(engine) if Events.acting(engine) >= 0 else obj.controller_id
	## ("As ~ is turned face up, you may choose another creature ...": a person's choice waits for an answer, so it goes on top of the stack and is
	## done before anything else, RulesEngine.finish_top_resolution)
	var asks: Array = []
	for a in _def(obj).abilities:
		if (a as Ability).kind == &"TRIGGERED" and str((a as Ability).trigger.get("on", "")) == "AS_TURNED_UP" and (a as Ability).effects.any(func(fx: AbilityEffect) -> bool: return str(fx.kind) in ASKS_AT_ONCE):
			asks.append_array((a as Ability).effects)
	if not asks.is_empty() and engine.interactive_seats.has(obj.controller_id):
		var last := AbilityEffect.new()
		last.kind = &"TURNED_UP"
		engine.put_synthetic(obj, obj.controller_id, asks + [last], {"at_once": true, "doer": doer, "back_to": engine.state.awaiting.get("player_id", engine.state.active_player_id)})
		return
	_as_it_turns_up(obj)
	turned_up(obj, doer)


## What an "as ~ is turned face up" can ask about.
const ASKS_AT_ONCE := ["CHOOSE_AS", "SHAPE"]


## It has been turned face up: what triggers on that (CR 708.8).
func turned_up(obj: GameObject, doer: int) -> void:
	engine.note_fact(doer, "turned_up")
	if engine.triggers != null:
		var up_ctx := engine.triggers._ctx_for(engine, obj)
		up_ctx["doer"] = doer
		engine.triggers._fire(engine, "TURNED_FACE_UP", obj, obj, up_ctx)


func can_turn_up(o: GameObject) -> bool:
	return o != null and o.face_down and (turn_up_cost(o) != "" or _morph_key(o) != "") and not RulesEngine.CombatRules.has(engine, o, "no_turn_up")


## The cost to turn a face-down permanent up: its morph cost, or its mana cost if it was manifested/cloaked as a creature.
func turn_up_cost(o: GameObject) -> String:
	var d := _def(o)
	if d == null or not o.face_down:
		return ""
	var kw := d.kw()
	for key in ["morph", "megamorph", "disguise"]:
		if kw.has(key):
			## "Turning ~ face up costs {1} less for each instant and sorcery card in your graveyard."
			var off := 0
			for ab in d.abilities:
				if ab is Ability and (ab as Ability).kind == &"STATIC" and (ab as Ability).static_spec.has("turn_up_less"):
					off += engine.amount_now(o, (ab as Ability).static_spec["turn_up_less"])
			return str(kw[key]) if off <= 0 else ManaCost.parse(str(kw[key])).less(off, "").to_text()
	if d.is_creature() and d.mana_cost != "" and (o.cast_mode == "manifest" or o.cast_mode == "cloak"):
		return d.mana_cost
	return ""


func _can_behold(pid: int, spell: GameObject, kin: String) -> bool:
	for zone_id in [EngineEnums.ZoneId.BATTLEFIELD, EngineEnums.ZoneId.HAND]:
		for oid in _zone_ids(zone_id, pid if zone_id == EngineEnums.ZoneId.HAND else -1):
			var o := _obj(int(oid))
			if o != null and o != spell and (o.controller_id == pid or zone_id == EngineEnums.ZoneId.HAND) and Query._matches(o, o, {"subtype": kin}):
				return true
	return false


## A creature's power for crewing, saddling or stationing: "~ crews Vehicles as though its power were 2 greater." on itself, or
## "Each creature you control crews ..." on something its controller has.
func crew_power(o: GameObject, act: String) -> int:
	var p := engine.power_of(o)
	## "~ crews Vehicles using its toughness rather than its power."
	## ("~ saddles Mounts and crews Vehicles using its toughness rather than its power.")
	if _def(o) != null and _def(o).abilities.any(func(a: Variant) -> bool:
			return a is Ability and (a as Ability).kind == &"STATIC" and (a as Ability).speaks(o, "crew_toughness") \
				and (act == "crew" if (a as Ability).static_spec["crew_toughness"] is bool else ((a as Ability).static_spec["crew_toughness"] as Array).has(act))):
		p = engine.toughness_of(o)
	## "Each creature you control with toughness greater than its power stations permanents using its toughness rather than its power."
	if OracleIr.RuleWords.standing(engine.state, "stout_help").any(func(pair: Array) -> bool:
			return (pair[0] as GameObject).controller_id == o.controller_id and (pair[1]["stout_help"]["acts"] as Array).has(act) and Query._matches(o, pair[0], pair[1]["stout_help"]["query"])):
		p = engine.toughness_of(o)
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var src := _obj(int(oid))
		if src == null or src.controller_id != o.controller_id or _def(src) == null or not _def(src).oracle_text.contains("as though its power were"):
			continue
		if engine.layers != null and engine.layers.loses_abilities(engine.state, src):
			continue
		for a in _def(src).abilities:
			var ab := a as Ability
			if ab == null or ab.kind != &"STATIC" or not ab.speaks(src, "crew_plus"):
				continue
			var plus: Dictionary = ab.static_spec["crew_plus"]
			if (plus["for"] as Array).has(act) and (bool(plus["each"]) or src.object_id == o.object_id):
				## ("as though his power were tripled")
				p = p * int(plus["times"]) if plus.has("times") else p + int(plus["n"])
	return p


## "Foretelling cards from your hand costs {1} less and can be done on any player's turn." (Cosmos Charger; CR 702.143a: {2})
func _foretell_price(pid: int) -> String:
	## "The first card you foretell each turn costs {0} to foretell."
	if int(engine.state.players[pid].turn_facts.get("foretold", 0)) == 0 \
			and RulesEngine.RuleWords.standing(engine.state, "foretell_first").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid):
		return "{0}"
	var n := 2
	for pair in RulesEngine.RuleWords.standing(engine.state, "foretell_easy"):
		if (pair[0] as GameObject).controller_id == pid:
			n -= int(pair[1]["foretell_easy"])
	return "{%d}" % maxi(0, n)


## "You may pay {0} rather than pay the echo cost for permanents you control." / "... the cycling cost of the first card you cycle each turn."
func free_key(pid: int, key: String) -> bool:
	return RulesEngine.RuleWords.standing(engine.state, "free_key").any(func(p: Array) -> bool:
		var rule: Dictionary = p[1]["free_key"]
		return (p[0] as GameObject).controller_id == pid and str(rule["key"]) == key and engine.layers.condition_met(engine.state, p[0], (p[1] as Dictionary).get("condition", {})) \
			and not (bool(rule.get("first", false)) and int(engine.state.players[pid].turn_facts.get(key, 0)) > 0))


## Untapped creatures to tap for crewing, or [] if the power isn't there. Chosen to waste as little power as possible.
func crew_creatures(pid: int, vehicle: GameObject, n: int, act: String = "crew") -> Array:
	var cands: Array = []
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o != null and o.controller_id == pid and not o.tapped and o.object_id != vehicle.object_id and _is_creature(o) \
				and not (act == "crew" and engine.CombatRules.has(engine, o, "no_crew")):
			cands.append(int(oid))
	cands.sort_custom(func(a, b) -> bool: return crew_power(_obj(int(a)), act) > crew_power(_obj(int(b)), act))
	var picked: Array = []
	var total := 0
	for cid in cands:
		if total >= n:
			break
		picked.append(cid)
		total += crew_power(_obj(int(cid)), act)
	if total < n:
		return []
	var i := picked.size() - 1
	while i >= 0:
		var p := crew_power(_obj(int(picked[i])), act)
		if total - p >= n:
			total -= p
			picked.remove_at(i)
		i -= 1
	return picked


func submit_special(action: GameAction) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var pid := action.player_id
	if engine.state.mode != EngineEnums.EngineMode.GIVING_PRIORITY or int(engine.state.awaiting.get("player_id", -1)) != pid:
		r.error = "not your priority"
		return r
	var obj := _obj(action.object_id)
	var def := _def(obj)
	if def == null or obj.controller_id != pid:
		r.error = "illegal source"
		return r
	var kw := kw_of(obj)
	var stack := engine.state.stack as MagicStack
	var base := stack.size()
	match str(action.extra.get("special", "")):
		"cycle":
			if obj.zone != EngineEnums.ZoneId.HAND or not kw.has("cycling") or not RulesEngine.RuleWords.standing(engine.state, "no_cycling").is_empty():
				r.error = "can't cycle that"
				return r
			if not free_key(pid, "cycling") and not CastCosts.pay_outside(self, pid, obj, kw, "cycling", str(kw.cycling.cost), action.extra):
				r.error = "can't pay"
				return r
			engine.note_fact(pid, "cycling")
			var cycled_name := Query.called(obj).to_lower()
			engine.state.players[pid].cycled_names[cycled_name] = int(engine.state.players[pid].cycled_names.get(cycled_name, 0)) + 1
			var ty := str(kw.cycling.type)
			obj.marks["being_cycled"] = true
			var cycled: GameObject = engine.discard_card(pid, obj.object_id)
			var fx: AbilityEffect = AbilityEffect.new()
			if ty == "":
				fx.kind = &"DRAW"
				fx.params = {"n": 1}
			else:
				fx.kind = &"SEARCH_LIBRARY"
				fx.params = {"filter": _cycling_filter(ty), "n": 1, "to": "HAND"}
			stack.place_at(engine.put_synthetic(null, pid, [fx], {"cycled": cycled if cycled != null else obj}, obj.object_id), base)
			## "When you cycle ~" goes on the stack above the cycling ability itself.
			if engine.triggers != null:
				## (its ability is about the card where it is now: "shuffle it into your library from your graveyard")
				if cycled != null and obj.marks.has("paid_x"):
					cycled.marks["paid_x"] = obj.marks["paid_x"]
				var about := cycled if cycled != null else obj
				engine.triggers.on_cycled(engine, about, pid)
				engine.triggers.fire_player_event(engine, "CYCLED", pid, {object_id = about.object_id})
				## "Whenever a player cycles a card" / "... an opponent cycles a card" (Stoic Champion)
				engine.triggers.fire_any_player_event(engine, "PLAYER_CYCLED", pid, {object_id = about.object_id})
		"companion":
			if obj.object_id != engine.state.players[pid].companion or pid != engine.state.active_player_id or not engine._is_main_phase() or not engine._stack_empty():
				r.error = "you can't do that now"
				return r
			if not engine.pay_now(pid, _cost("{3}")):
				r.error = "can't pay"
				return r
			Gannet.take_companion(engine, pid)
		"assist":
			if Gannet.helpers(engine, pid, obj).is_empty():
				r.error = "nobody can help you cast that"
				return r
			var asks := AbilityEffect.new()
			asks.kind = &"ASSIST"
			engine.put_synthetic(obj, pid, [asks], {"at_once": true, "back_to": pid, "object_id": obj.object_id})
			engine.do_at_once()
		"suspend":
			if obj.zone != EngineEnums.ZoneId.HAND or not kw.has("suspend") or not engine._timing_ok_to_cast(pid, obj):
				r.error = "can't suspend that"
				return r
			var sux := -1 if kw.suspend.n is int else int(action.extra.get("x", 0))
			if sux == 0 or not engine.pay_now(pid, _x_cost(str(kw.suspend.cost), sux)):
				r.error = "can't pay"
				return r
			var ex: GameObject = engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, pid)
			if ex != null:
				ex.counters["time"] = int(kw.suspend.n) if sux < 0 else sux
				ex.cast_mode = "suspend"
		"reinforce":
			var rfx := -1 if not kw.has("reinforce") or kw.reinforce.n is int else int(action.extra.get("x", 0))
			var rto := int(action.extra.get("target_id", 0))
			if obj.zone != EngineEnums.ZoneId.HAND or not kw.has("reinforce") or not engine.targeting.is_legal(engine, CREATURE_SLOT, rto, obj.object_id):
				r.error = "can't reinforce that"
				return r
			if rfx == 0 or not engine.pay_now(pid, _x_cost(str(kw.reinforce.cost), rfx)):
				r.error = "can't pay"
				return r
			engine.discard_card(pid, obj.object_id)
			var rf := AbilityEffect.new()
			rf.kind = &"PUT_COUNTER"
			rf.params = {"target": 0, "name": "+1/+1", "n": int(kw.reinforce.n) if rfx < 0 else rfx}
			var re := engine.put_synthetic(null, pid, [rf], {}, obj.object_id)
			if re != null:
				re.targets = [rto]
				check_ward(re)
				stack.place_at(re, base)
		"ninjutsu":
			return _ninjutsu(action, obj, kw)
		"turn_up":
			if not can_turn_up(obj):
				r.error = "not face down"
				return r
			engine._pay_act = "turn_up"
			var up_paid := CastCosts.pay_outside(self, pid, obj, kw, _morph_key(obj), turn_up_cost(obj), action.extra)
			engine._pay_act = ""
			if not up_paid:
				r.error = "can't pay"
				return r
			if kw.has("megamorph"):
				engine.add_counters(obj, "+1/+1", 1)
			turn_up_now(obj)
			engine.do_at_once()
		"end_aura":
			if str(obj.marks.get("as_aura", "")) == "" or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
				r.error = "it isn't an Aura"
				return r
			if not engine.pay_now(pid, _cost(str(obj.marks["as_aura"]))):
				r.error = "can't pay"
				return r
			obj.marks.erase("as_aura")
			obj.marks.erase("enchant")
			obj.attached_to = 0
		"encore", "eternalize", "embalm":
			var sp := str(action.extra.get("special", ""))
			var sorcery_now: bool = pid == engine.state.active_player_id and engine._is_main_phase() and engine._stack_empty()
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has(sp) or not sorcery_now:
				r.error = "can't %s that" % sp
				return r
			if not CastCosts.pay_outside(self, pid, obj, kw, sp, str(kw[sp]), action.extra):
				r.error = "can't pay"
				return r
			var card_def := def
			engine.triggers.on_ability_activated(engine, obj, pid, null, null, sp)
			engine.state.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, obj.owner_id)
			if sp == "encore":
				_encore_tokens(pid, card_def)
			else:
				_zombie_copy(pid, card_def, "B" if sp == "eternalize" else "W", sp == "eternalize")
		"crew":
			var need := int(kw.get("crew", 0))
			var pick := crew_creatures(pid, obj, need)
			if need <= 0 or pick.is_empty():
				r.error = "not enough power to crew"
				return r
			if bool(kw.get("crew_once", false)) and int(obj.marks.get("crewed_turn", -1)) == engine.state.turn_number:
				r.error = "crewed already this turn"
				return r
			obj.marks["crewed_by"] = pick + (obj.marks.get("crewed_by", []) as Array if int(obj.marks.get("crewed_turn", -1)) == engine.state.turn_number else [])
			obj.marks["crewed_turn"] = engine.state.turn_number
			for cid in pick:
				_obj(int(cid)).tapped = true
			engine.animate_until_eot(obj, ["Artifact", "Creature"])
			_crewed(obj, pick, "CREWED", "CREWS")
		_:
			var err := _submit_more(pid, obj, def, kw, action.extra)
			if err != "":
				r.error = err
				return r
	engine.state.passed_since_action.clear()
	r.ok = true
	return r


# --- More special actions and activated keyword abilities --------------------------------------------
# Plot (CR 702.170), foretell (CR 702.143), transmute (CR 702.53), channel / forecast (CR 702.57) from the hand;
# unearth (CR 702.84), scavenge (CR 702.97) from the graveyard; outlast (CR 702.107), level up (CR 702.87),
# station (CR 702.184), saddle (CR 702.171), fortify (CR 702.67), reconfigure (CR 702.151) on the battlefield.

func _more_specials(pid: int, sorcery_ok: bool) -> Array:
	var out: Array = []
	var st := engine.state
	var my_turn := pid == st.active_player_id
	var top := plots_from_top(pid) if sorcery_ok else null
	if top != null and engine.can_afford(pid, _kcost(pid, top, "plot", str(kw_of(top).plot))):
		out.append(_special(pid, top, "plot", "Plot %s" % str(kw_of(top).plot), "Exile it from the top of your library; cast it free on a later turn as a sorcery"))
	for oid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
		var obj := _obj(int(oid))
		var def := _def(obj)
		if def == null:
			continue
		var kw := kw_of(obj)
		if kw.has("plot") and sorcery_ok and engine.can_afford(pid, _kcost(pid, obj, "plot", str(kw.plot))):
			out.append(_special(pid, obj, "plot", "Plot %s" % str(kw.plot), "Exile it; cast it free on a later turn as a sorcery"))
		if kw.has("foretell") and (my_turn or not RulesEngine.RuleWords.standing(engine.state, "foretell_easy").filter(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid).is_empty()) \
				and engine.can_afford_act(pid, _cost(_foretell_price(pid)), "foretell"):
			out.append(_special(pid, obj, "foretell", "Foretell (%s)" % _foretell_price(pid), "Exile it; cast it for %s on a later turn" % str(kw.foretell)))
		if kw.has("transmute") and sorcery_ok and engine.can_afford(pid, _kcost(pid, obj, "transmute", str(kw.transmute))):
			out.append(_special(pid, obj, "transmute", "Transmute %s" % str(kw.transmute), "Discard it: find a card with mana value %d" % def.cmc))

	if sorcery_ok:
		for gid in _zone_ids(EngineEnums.ZoneId.GRAVEYARD, pid):
			var g := _obj(int(gid))
			var gd := _def(g)
			if gd == null:
				continue
			var gk := kw_of(g)
			if gk.has("unearth"):
				for uway in CastCosts.ways(self, pid, g, gk, "unearth", str(gk.unearth)):
					out.append(_special(pid, g, "unearth", "Unearth %s" % str(uway.text), "Return it with haste; exile it at end of turn or if it would leave", uway.extra))
			if gk.has("scavenge") and engine.can_afford(pid, _kcost(pid, g, "scavenge", str(gk.scavenge))) and not _creatures_of(pid).is_empty():
				out.append(_special(pid, g, "scavenge", "Scavenge %s" % str(gk.scavenge), "Exile it: %s +1/+1 counters on a creature" % gd.power))
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null or o.controller_id != pid or o.face_down:
			continue
		var k := kw_of(o)
		## Aura swap (CR 702.65): any time you have priority; needs an Aura card in hand that fits what this one enchants.
		if k.has("aura_swap") and o.owner_id == pid and o.attached_to != 0 and engine.can_afford(pid, _kcost(pid, o, "aura_swap", str(k.aura_swap))) and _aura_swap_targets(pid, o) > 0:
			out.append(_special(pid, o, "aura_swap", "Aura swap %s" % str(k.aura_swap), "Exchange it with an Aura card in your hand"))
		if not sorcery_ok:
			continue
		if k.has("transfigure") and _def(o) != null and engine.can_afford(pid, _kcost(pid, o, "transfigure", str(k.transfigure))):
			out.append(_special(pid, o, "transfigure", "Transfigure %s" % str(k.transfigure), "Sacrifice it: search for a creature with mana value %d" % _def(o).cmc))
		if k.has("outlast") and not o.tapped and not o.summoned_this_turn and engine.can_afford(pid, _kcost(pid, o, "outlast", str(k.outlast))):
			out.append(_special(pid, o, "outlast", "Outlast %s" % str(k.outlast), "Tap: a +1/+1 counter"))
		if k.has("level_up") and engine.can_afford(pid, _kcost(pid, o, "level_up", str(k.level_up))):
			out.append(_special(pid, o, "level_up", "Level up %s" % str(k.level_up), "A level counter (level %d now)" % int(o.counters.get("level", 0))))
		if k.has("station"):
			var helper := _station_helper(pid, o)
			if helper != null:
				out.append(_special(pid, o, "station", "Station (tap %s)" % _label(helper), "Charge counters equal to its power (%d now)" % int(o.counters.get("charge", 0))))
		if k.has("saddle") and int(o.marks.get("saddled_turn", -1)) != engine.state.turn_number and not crew_creatures(pid, o, int(k.saddle), "saddle").is_empty():
			out.append(_special(pid, o, "saddle", "Saddle %d" % int(k.saddle), "Tap creatures with total power %d: saddled this turn" % int(k.saddle)))
		if k.has("fortify") and engine.can_afford(pid, _kcost(pid, o, "fortify", str(k.fortify))) and _best_land(pid) != null:
			out.append(_special(pid, o, "fortify", "Fortify %s" % str(k.fortify), "Attach to a land you control"))
		if k.has("reconfigure"):
			var ways: Array = [{}] if engine.can_afford(pid, _kcost(pid, o, "reconfigure", str(k.reconfigure))) else []
			if int(k.get("reconfigure_energy", 0)) > 0 and engine.state.players[pid].energy >= int(k["reconfigure_energy"]):
				ways.append({"energy": int(k["reconfigure_energy"])})
			for way in ways:
				var price := "{E}".repeat(int(way["energy"])) if way.has("energy") else str(k.reconfigure)
				if o.attached_to != 0:
					out.append(_special(pid, o, "reconfigure", "Reconfigure %s" % price, "Unattach", way))
					continue
				for wearer in _reconfigure_hosts(pid, o):
					out.append(_special(pid, o, "reconfigure", "Reconfigure %s: onto %s" % [price, _label(wearer)], "Attach to it (it stops being a creature)",
						(way as Dictionary).merged({"host": (wearer as GameObject).object_id})))
	return out


func _submit_more(pid: int, obj: GameObject, def: CardDefinition, kw: Dictionary, extra: Dictionary) -> String:
	var st := engine.state
	var sp := str(extra.get("special", ""))
	var sorcery_ok: bool = pid == st.active_player_id and engine._is_main_phase() and engine._stack_empty()
	var k := kw_of(obj) if obj.zone == EngineEnums.ZoneId.BATTLEFIELD else kw
	match sp:
		"unlock":
			var door := int(extra.get("door", -1))
			var open: Array = Rooms.doors(obj)
			if not sorcery_ok or door < 0 or door >= open.size() or bool(open[door]):
				return "that door can't be unlocked now"
			if not engine.pay_act(pid, Rooms.price(engine, obj, door), "unlock"):
				return "can't pay"
			Rooms.unlock(engine, obj, door)
		"plot":
			if (obj.zone != EngineEnums.ZoneId.HAND and plots_from_top(pid) != obj) or not kw.has("plot") or not sorcery_ok:
				return "can't plot that"
			if not engine.pay_now(pid, _kcost(pid, obj, "plot", str(kw.plot))):
				return "can't pay"
			var ex: GameObject = st.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, pid)
			if ex != null:
				ex.exile_cast = "plot"
				ex.plotted_turn = st.turn_number
				if engine.triggers != null:
					engine.triggers.fire_object_event(engine, "PLOTTED", ex, {player_id = pid, object_id = ex.object_id})
		"foretell":
			if obj.zone != EngineEnums.ZoneId.HAND or not kw.has("foretell") or (pid != st.active_player_id \
					and not RulesEngine.RuleWords.standing(st, "foretell_easy").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == pid)):
				return "can't foretell that"
			if not engine.pay_act(pid, _cost(_foretell_price(pid)), "foretell"):
				return "can't pay"
			var fx: GameObject = st.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, pid)
			if fx != null:
				fx.marks["foretell_cost"] = str(kw.foretell)
				fx.exile_cast = "foretell"
				## (face down: only its owner may look at it, CR 702.143a)
				fx.face_down = true
				fx.foretold_turn = st.turn_number
				engine.note_fact(pid, "foretold")
				if engine.triggers != null:
					engine.triggers.on_you(engine, "YOU_FORETELL", pid, fx)
		"transmute":
			if obj.zone != EngineEnums.ZoneId.HAND or not kw.has("transmute") or not sorcery_ok:
				return "can't transmute that"
			if not engine.pay_now(pid, _kcost(pid, obj, "transmute", str(kw.transmute))):
				return "can't pay"
			## CR 702.53a: an ability like any other, so it can be answered and the card is chosen as it resolves.
			var mfx := AbilityEffect.new()
			mfx.kind = &"SEARCH_LIBRARY"
			mfx.params = {"filter": {"mv": def.cmc}, "n": 1, "to": "HAND"}
			engine.discard_card(pid, obj.object_id)
			engine.put_synthetic(null, pid, [mfx], {}, obj.object_id)

		"unearth":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has("unearth") or not sorcery_ok:
				return "can't unearth that"
			if not CastCosts.pay_outside(self, pid, obj, kw, "unearth", str(kw.unearth), extra):
				return "can't pay"
			var back: GameObject = st.zones.move(obj.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
			if back != null:
				back.unearthed = true
				back.granted_haste = true
		"scavenge":
			if obj.zone != EngineEnums.ZoneId.GRAVEYARD or not kw.has("scavenge") or not sorcery_ok:
				return "can't scavenge that"
			var who := _best_creature(pid)
			if who == null:
				return "no creature"
			if not engine.pay_now(pid, _kcost(pid, obj, "scavenge", str(kw.scavenge))):
				return "can't pay"
			var n := int(def.power) if def.power.is_valid_int() else 0
			st.zones.move(obj.object_id, EngineEnums.ZoneId.EXILE, pid)
			engine.add_counters(who, "+1/+1", n)
		"transfigure":
			if obj.zone != EngineEnums.ZoneId.BATTLEFIELD or not k.has("transfigure") or not sorcery_ok:
				return "can't transfigure that"
			if not engine.pay_now(pid, _kcost(pid, obj, "transfigure", str(k.transfigure))):
				return "can't pay"
			## CR 702.71a: sacrifice it, then search for a creature card with the same mana value.
			var mv := def.cmc
			st.zones.sacrifice(obj.object_id)
			var tfx := AbilityEffect.new()
			tfx.kind = &"SEARCH_LIBRARY"
			tfx.params = {"filter": {"type": "creature", "mv": mv}, "n": 1, "to": "BATTLEFIELD"}
			engine.put_synthetic(null, pid, [tfx], {}, obj.object_id)
		"aura_swap":
			if obj.zone != EngineEnums.ZoneId.BATTLEFIELD or not k.has("aura_swap") or obj.attached_to == 0:
				return "can't aura swap that"
			if _aura_swap_targets(pid, obj) <= 0:
				return "no Aura in your hand fits"
			if not engine.pay_now(pid, _kcost(pid, obj, "aura_swap", str(k.aura_swap))):
				return "can't pay"
			var sfx := AbilityEffect.new()
			sfx.kind = &"AURA_SWAP"
			engine.put_synthetic(obj, pid, [sfx], {})
		"outlast":
			if not k.has("outlast") or obj.tapped or not sorcery_ok:
				return "can't outlast"
			if not engine.pay_now(pid, _kcost(pid, obj, "outlast", str(k.outlast))):
				return "can't pay"
			obj.tapped = true
			engine.add_counters(obj, "+1/+1", 1)
			engine.triggers.on_ability_activated(engine, obj, pid, null, null, "outlast")
		"level_up":
			if not k.has("level_up") or not sorcery_ok:
				return "can't level up"
			if not engine.pay_now(pid, _kcost(pid, obj, "level_up", str(k.level_up))):
				return "can't pay"
			engine.add_counters(obj, "level", 1, pid)
		"station":
			var helper := _station_helper(pid, obj)
			if not k.has("station") or helper == null or not sorcery_ok:
				return "can't station"
			helper.tapped = true
			engine.add_counters(obj, "charge", maxi(0, crew_power(helper, "station")), pid)
		"saddle":
			var pick := crew_creatures(pid, obj, int(k.get("saddle", 0)), "saddle")
			if not k.has("saddle") or pick.is_empty() or not sorcery_ok:
				return "can't saddle"
			for cid in pick:
				_obj(int(cid)).tapped = true
			obj.marks["saddled_by"] = pick + (obj.marks.get("saddled_by", []) as Array if int(obj.marks.get("saddled_turn", -1)) == st.turn_number else [])
			obj.marks["saddled_turn"] = st.turn_number
			_crewed(obj, pick, "SADDLED", "SADDLES")
		"fortify":
			var land := _best_land(pid)
			if not k.has("fortify") or land == null or not sorcery_ok:
				return "can't fortify"
			if not engine.pay_now(pid, _kcost(pid, obj, "fortify", str(k.fortify))):
				return "can't pay"
			obj.attached_to = land.object_id
		"reconfigure":
			if not k.has("reconfigure") or not sorcery_ok:
				return "can't reconfigure"
			var host: GameObject = null
			if obj.attached_to == 0:
				var hosts := _reconfigure_hosts(pid, obj)
				if hosts.is_empty():
					return "no creature to attach to"
				host = hosts[0]
				for c in hosts:
					if (c as GameObject).object_id == int(extra.get("host", 0)):
						host = c
			if int(extra.get("energy", 0)) > 0 and int(extra["energy"]) == int(k.get("reconfigure_energy", 0)):
				if st.players[pid].energy < int(extra["energy"]):
					return "can't pay"
				st.players[pid].spend_energy(int(extra["energy"]))
			elif not engine.pay_now(pid, _kcost(pid, obj, "reconfigure", str(k.reconfigure))):
				return "can't pay"
			obj.attached_to = host.object_id if host != null else 0
		_:
			return "unknown action"
	return ""


## The creatures that Equipment could be attached to with reconfigure (CR 702.151a), the strongest first.
func _reconfigure_hosts(pid: int, gear: GameObject) -> Array:
	var out := _creatures_of(pid).filter(func(c: GameObject) -> bool: return c.object_id != gear.object_id and AbilityExecutor.AttachEffects.may_be_on(engine, gear, c.object_id))
	out.sort_custom(func(a: GameObject, b: GameObject) -> bool: return engine.power_of(a) > engine.power_of(b))
	return out


## How many Aura cards in `pid`'s hand could replace `aura` (aura swap, CR 702.65).
func _aura_swap_targets(pid: int, aura: GameObject) -> int:
	var host := _obj(aura.attached_to)
	if host == null or _def(host) == null:
		return 0
	var n := 0
	for hid in _zone_ids(EngineEnums.ZoneId.HAND, pid):
		var c := _def(_obj(int(hid)))
		if c != null and KeywordActions.aura_can_enchant(c, _def(host)):
			n += 1
	return n



func _creatures_of(pid: int) -> Array:
	var out: Array = []
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o != null and o.controller_id == pid and _is_creature(o):
			out.append(o)
	return out


func _best_creature(pid: int) -> GameObject:
	var best: GameObject = null
	for c in _creatures_of(pid):
		if best == null or engine.power_of(c) > engine.power_of(best):
			best = c
	return best


func _best_land(pid: int) -> GameObject:
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o != null and o.controller_id == pid and _def(o) != null and _def(o).is_land():
			return o
	return null


## Station: the untapped other creature with the most power to tap.
func _station_helper(pid: int, ship: GameObject) -> GameObject:
	var best: GameObject = null
	for c in _creatures_of(pid):
		var co := c as GameObject
		if co.object_id == ship.object_id or co.tapped:
			continue
		if best == null or crew_power(co, "station") > crew_power(best, "station"):
			best = co
	return best


## Encore (CR 702.141a): for each opponent, a token copy that attacks that opponent this turn if able, with haste,
## sacrificed at the beginning of the next end step.
func _encore_tokens(pid: int, card_def: CardDefinition) -> void:
	for p in engine.state.players:
		if p.player_id == pid or p.lost:
			continue
		var d := card_def.copy_def()
		d.type_line = "Token " + d.type_line if not d.type_line.begins_with("Token") else d.type_line
		var t: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = d, is_token = true, controller_id = pid})
		if t == null:
			continue
		t.granted_haste = true
		t.sacrifice_at_end = true
		t.goaded_by = [p.player_id]
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {from_id = 0, to_id = t.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0})


## Eternalize (CR 702.129a) / embalm (CR 702.128a): a token copy that is a Zombie in addition to its types, with no
## mana cost; eternalize also makes it a black 4/4.
func _zombie_copy(pid: int, card_def: CardDefinition, color: String, four_four: bool) -> void:
	var d := card_def.copy_def()
	d.mana_cost = ""
	d.colors = PackedStringArray([color])
	var parts := d.type_line.split("—")
	var left := parts[0].strip_edges()
	var subs := parts[1].strip_edges() if parts.size() > 1 else ""
	d.type_line = "Token %s — Zombie%s" % [left, (" " + subs) if subs != "" else ""]
	if four_four:
		d.power = "4"
		d.toughness = "4"
	var t: GameObject = engine.state.zones.create(pid, EngineEnums.ZoneId.BATTLEFIELD, {definition = d, is_token = true, controller_id = pid})
	if t != null:
		engine.state.log.append(EngineEnums.EventType.ZONE_CHANGE, pid, {from_id = 0, to_id = t.object_id, from_zone = -1, to_zone = EngineEnums.ZoneId.BATTLEFIELD, linked_from = 0})
		engine.executor.more_tokens(engine, pid, d)


func _cycling_filter(ty: String) -> Dictionary:
	match ty:
		"land":
			return {"type": "land"}
		"basic land":
			return {"type": "land", "basic_land": true}
		"artifact land":
			return {"type": "land", "and_types": ["artifact"]}
		"plains", "island", "swamp", "mountain", "forest":
			return {"type": "land", "subtype": ty.capitalize()}
		_:
			return {"type": "creature", "subtype": ty.capitalize()}


func _ninjutsu(action: GameAction, ninja: GameObject, kw: Dictionary) -> SubmitResult:
	var r := SubmitResult.new()
	r.ok = false
	var pid := action.player_id
	var aid := int(action.extra.get("attacker_id", 0))
	var from_there := ninja.zone == EngineEnums.ZoneId.HAND or (ninja.zone == EngineEnums.ZoneId.COMMAND and bool(kw.get("commander_ninjutsu", false)))
	if not from_there or not kw.has("ninjutsu") or not _unblocked_attackers(pid).has(aid):
		r.error = "no unblocked attacker"
		return r
	if not engine.pay_now(pid, _kcost(pid, ninja, "ninjutsu", str(kw.ninjutsu))):
		r.error = "can't pay"
		return r
	engine.triggers.on_ability_activated(engine, ninja, pid, null, null, "ninjutsu")
	var cs := engine.state.combat as CombatState
	var defender := int(cs.defenders.get(aid, cs.defending_player_id))
	var at := int(cs.attacked.get(aid, 0))
	cs.leave(aid)
	var back: GameObject = engine.state.zones.move(aid, EngineEnums.ZoneId.HAND, _obj(aid).owner_id)
	var landed: GameObject = engine.state.zones.move(ninja.object_id, EngineEnums.ZoneId.BATTLEFIELD, pid)
	if landed != null:
		engine.land_tapped(landed)
		cs.attacker_ids.append(landed.object_id)
		cs.defenders[landed.object_id] = defender
		## (the same player, planeswalker or battle: CR 702.49c)
		if at != 0:
			cs.attacked[landed.object_id] = at
	r.ok = back != null
	return r


# --- Ward (CR 702.21) -----------------------------------------------------------------------------

## {"cost": "{2}", "life": 0} for a permanent with ward, else {}.
func ward_of(o: GameObject) -> Dictionary:
	if o == null:
		return {}
	var kw := kw_of(o) if not o.face_down else {}
	if kw.has("ward"):
		return kw.ward
	if o.ward_extra != "":
		return {"cost": o.ward_extra, "life": 0}
	return {}


## Every ward the permanent has: its own and the ones others give it ("Dragons you control have ward {1}"). Each triggers by itself
## (CR 702.21b).
func wards_of(o: GameObject) -> Array:
	## ("Ward abilities of those creatures don't trigger.")
	if o == null or RulesEngine.RuleWords.standing(engine.state, "no_ward").any(func(p: Array) -> bool: return Query._matches(o, p[0], p[1]["no_ward"])):
		return []
	var out: Array = []
	if not (engine.layers != null and engine.layers.loses_abilities(engine.state, o)):
		var gone := engine.lost_kw(o, "ward")
		var own := ward_of(o)
		if not own.is_empty() and not gone:
			out.append(own)
		## "~ has ward {X}, where X is the number of experience counters you have."
		if o.definition is CardDefinition and not o.face_down and not gone:
			for a in (o.definition as CardDefinition).abilities:
				if a is Ability and (a as Ability).static_spec.has("ward_x") and (a as Ability).speaks(o, "ward_x"):
					out.append({"cost": "{%d}" % maxi(0, engine.amount_now(o, (a as Ability).static_spec["ward_x"])), "life": 0})
	if engine.layers != null:
		for k in engine.layers.snapshot(engine.state, o).get("keywords", PackedStringArray()):
			if str(k).to_lower().begins_with("ward {"):
				out.append({"cost": str(k).substr(5), "life": 0})
			elif str(k).to_lower().begins_with("ward—"):
				var given := {}
				if KeywordLines._one(str(k).to_lower(), given) and given.has("ward"):
					out.append(given.ward)
	return out


## Called when a spell or ability goes on the stack: each of its targets with ward gets a ward trigger.
func check_ward(entry: StackEntry) -> void:
	if entry == null:
		return
	var seen := {}
	Events.aimed(engine, entry)
	for tid in entry.targets:
		var t := _obj(int(tid))
		## "When ~ becomes the target of a spell or ability, sacrifice it." / "... an opponent controls, ..." / "Whenever ~ becomes
		## the target of a spell, ..." / "... a spell or ability you control for the first time each turn" (valiant) (CR 603.2):
		## once per spell or ability, however many of its targets it is.
		if t != null and t.zone == EngineEnums.ZoneId.BATTLEFIELD and engine.triggers != null and not seen.has(t.object_id):
			seen[t.object_id] = true
			engine.triggers.on_becomes_target(engine, t, entry.controller_id)
			for tab in engine.triggers._triggered(engine, t, "BECOMES_TARGET"):
				var trg: Dictionary = (tab as Ability).trigger
				if bool(trg.get("opp_only", false)) and t.controller_id == entry.controller_id:
					continue
				if bool(trg.get("spell_only", false)) and entry.kind != StackEntry.Kind.SPELL:
					continue
				var by := str(trg.get("by", "ANY"))
				if (by == "YOU" and entry.controller_id != t.controller_id) or (by == "OPPONENT" and entry.controller_id == t.controller_id):
					continue
				engine.triggers._put_trigger(engine, t, tab as Ability, {"controller_of_source": entry.controller_id, "object_id": t.object_id, "player_id": entry.controller_id,
					"spell_stack_id": entry.stack_id})
			## "Whenever enchanted creature becomes the target of a spell or ability, exile that creature." (Crystallization): the
			## Auras on it watch for it.
			for att_id in engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD).object_ids:
				var att: GameObject = engine.state.objects.get(att_id)
				if att == null or att.attached_to != t.object_id:
					continue
				for aab in engine.triggers._triggered(engine, att, "ENCHANTED_BECOMES_TARGET"):
					if bool((aab as Ability).trigger.get("spell_only", false)) and entry.kind != StackEntry.Kind.SPELL:
						continue
					engine.triggers._put_trigger(engine, att, aab as Ability, {"object_id": t.object_id, "player_id": entry.controller_id, "spell_stack_id": entry.stack_id})
		if t == null or t.zone != EngineEnums.ZoneId.BATTLEFIELD or t.controller_id == entry.controller_id:
			continue
		for w in wards_of(t):
			var fx := AbilityEffect.new()
			fx.kind = &"WARD"
			fx.params = {"cost": str(w.get("cost", "")), "life": int(w.get("life", 0)), "target_stack_id": entry.stack_id}
			for more in ["costs", "bend"]:
				if w.has(more):
					fx.params[more] = w[more]
			engine.put_synthetic(t, t.controller_id, [fx], {})


# --- Turn hooks -------------------------------------------------------------------------------------

## Untap step, before untapping: goad wears off, permanents with phasing phase in or out.
func on_untap(pid: int) -> void:
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		if o == null:
			continue
		if o.goaded_by.has(pid):
			o.goaded_by.erase(pid)
	## Phase in what was phased out under this player's control, then phase out their permanents with phasing.
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return
	## Phasing in and out happens at the same time (CR 502.13): what just came in doesn't go straight back out.
	var came_in: Array = []
	var stay_out: bool = not RulesEngine.RuleWords.standing(engine.state, "no_phase_in").is_empty()
	## ("Until the end of your next turn, they can't phase in.": over once that turn is)
	for h in engine.state.held_out.duplicate():
		if h.has("seat"):
			if h.has("mine"):
				engine.state.held_out.erase(h)
			elif int(h["seat"]) == pid and engine.state.turn_number > int(h["made"]):
				h["mine"] = engine.state.turn_number
	for oid2 in engine.state.objects.keys():
		var p := _obj(int(oid2))
		if p != null and p.phased_out and p.controller_id == pid and not stay_out and not p.marks.has("on a ride") \
				and not engine.state.held_out.any(func(h: Dictionary) -> bool: return int(h["oid"]) == int(oid2)):
			p.phased_out = false
			came_in.append(p.object_id)
			if not bf.object_ids.has(p.object_id):
				bf.object_ids.append(p.object_id)
	for oid3 in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var q := _obj(int(oid3))
		if q != null and q.controller_id == pid and kw_of(q).has("phasing") and not q.phased_out and not came_in.has(q.object_id) and not RulesEngine.CombatRules.has(engine, q, "no_phase"):
			q.phased_out = true
			bf.object_ids.erase(q.object_id)
			engine.triggers.fire_object_event(engine, "PHASED_OUT", q, engine.triggers._ctx_for(engine, q))
	for in_id in came_in:
		engine.triggers.fire_object_event(engine, "PHASED_IN", _obj(int(in_id)), engine.triggers._ctx_for(engine, _obj(int(in_id))))


## A Vehicle was crewed or a Mount saddled (CR 702.122, 702.171): triggers of the one, then of each creature tapped for it.
func _crewed(obj: GameObject, by: Array, on: String, each_on: String) -> void:
	if engine.triggers == null:
		return
	engine.triggers.fire_object_event(engine, on, obj, engine.triggers._ctx_for(engine, obj))
	for cid in by:
		var c := _obj(int(cid))
		if c != null:
			var ctx := engine.triggers._ctx_for(engine, c)
			ctx["other_id"] = obj.object_id
			engine.triggers.fire_object_event(engine, each_on, c, ctx)


## Upkeep and end step beginnings, called from the trigger manager.
func on_step_begin(step: int, active: int) -> void:
	if step == EngineEnums.Step.PRECOMBAT_MAIN and active >= 0 and active < engine.state.players.size() and engine.state.players[active].rad > 0:
		var glow := AbilityEffect.new()
		glow.kind = &"RAD_TURN"
		engine.put_synthetic(null, active, [glow], {})
	if step == EngineEnums.Step.PRECOMBAT_MAIN:
		Fair.main_phase(engine, active)
	if step == EngineEnums.Step.UPKEEP:
		_suspend_tick(active)
		_rebound_tick(active)
		## Epic (CR 702.50a): "At the beginning of each of your upkeeps, copy this spell except for its epic ability."
		if active >= 0 and active < engine.state.players.size():
			for ei in engine.state.players[active].epic_spells.size():
				var again := AbilityEffect.new()
				again.kind = &"EPIC_COPY"
				again.params = {"i": ei}
				engine.put_synthetic(null, active, [again], {}, int((engine.state.players[active].epic_spells[ei] as StackEntry).source_id))
		## The initiative (CR 725.2): its holder ventures into Undercity at the beginning of their upkeep.
		if engine.state.initiative_id == active:
			var vfx := AbilityEffect.new()
			vfx.kind = &"VENTURE"
			vfx.params = {"dungeon": "undercity"}
			engine.put_synthetic(null, active, [vfx], {})
	elif step == EngineEnums.Step.END:
		for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
			var o := _obj(int(oid))
			if o != null and o.dashed and o.controller_id == active:
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.HAND, o.owner_id)
				continue
			## Encore tokens are sacrificed at the beginning of the next end step (CR 702.141a); blitz draws a card
			## when the creature dies (CR 702.152a).
			if o != null and o.sacrifice_at_end:
				var blitzed := bool(o.marks.get("blitzed", false))
				var who := o.controller_id
				var gone: GameObject = engine.state.zones.sacrifice(o.object_id)
				if blitzed and gone != null and gone.zone == EngineEnums.ZoneId.GRAVEYARD:
					engine.draw_card(who)
				continue
			## Unearth (CR 702.84a): exiled at the beginning of the next end step.
			if o != null and o.unearthed:
				engine.state.zones.move(o.object_id, EngineEnums.ZoneId.EXILE, o.owner_id)
				continue
			## Warp (CR 702.185a): exiled at the beginning of the next end step; it may be cast from exile later.
			if o != null and bool(o.marks.get("warped", false)):
				var ex_w: GameObject = engine.state.zones.move(o.object_id, EngineEnums.ZoneId.EXILE, o.owner_id)
				if ex_w != null:
					ex_w.exile_cast = "warp"
					ex_w.plotted_turn = engine.state.turn_number
				continue
			## Impending (CR 702.176a): at the beginning of your end step, remove a time counter.
			if o != null and o.controller_id == active and o.cast_mode == "impending" and int(o.counters.get("time", 0)) > 0:
				o.counters["time"] = int(o.counters["time"]) - 1


func _suspend_tick(active: int) -> void:
	for oid in _zone_ids(EngineEnums.ZoneId.EXILE, active):
		var o := _obj(int(oid))
		if o != null and o.marks.has("held"):
			AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.wear_off(engine, o)
			continue
		## (Alaundo the Seer's cards have no such ability: only his own takes their counters off)
		if o == null or o.cast_mode != "suspend" or int(o.counters.get("time", 0)) <= 0 or o.marks.has("held_still"):
			continue
		var left := int(o.counters["time"]) - 1
		o.counters["time"] = left
		if left <= 0:
			o.counters.erase("time")
			cast_now(active, o.object_id, {"mode": "suspend"}, true)


func _rebound_tick(active: int) -> void:
	var keep: Array = []
	for q in engine.state.rebound_queue:
		var qd: Dictionary = q
		if int(qd.owner) == active and int(qd.turn) < engine.state.turn_number:
			var o := _obj(int(qd.object_id))
			if o != null and o.zone == EngineEnums.ZoneId.EXILE:
				cast_now(active, o.object_id, {"mode": "rebound"}, true)
		else:
			keep.append(q)
	engine.state.rebound_queue = keep


## "each opponent and planeswalker it has dealt damage to this game" (The Fallen): remembered only by what says so.
func hurt_ever(source: GameObject, what: int) -> void:
	if source.definition is CardDefinition and (source.definition as CardDefinition).oracle_text.contains("damage to this game"):
		var all: Array = source.marks.get_or_add("hurt_ever", [])
		if not all.has(what):
			all.append(what)


## Damage dealt to a player (any source); combat damage also records which creature types connected (prowl).
func note_player_damaged(pid: int, source: GameObject, combat: bool, amount: int = 0) -> void:
	if pid < 0 or pid >= engine.state.players.size():
		return
	engine.state.players[pid].damaged_this_turn = true
	engine.state.players[pid].damage_this_turn += amount
	if source != null:
		var from_it := "hit_by_%d" % source.object_id
		engine.state.players[pid].turn_facts[from_it] = int(engine.state.players[pid].turn_facts.get(from_it, 0)) + amount
	if source != null:
		source.marks["dealt damage"] = true
		hurt_ever(source, TargetingManager.encode_player(pid))
	if source != null and engine.is_creature_now(source) and not engine.state.players[pid].hurt_by_turn.has(source.object_id):
		engine.state.players[pid].hurt_by_turn.append(source.object_id)
		engine.state.players[pid].ever_struck_by[source.object_id] = true
	if not combat:
		engine.state.players[pid].noncombat_damaged_turn = engine.state.turn_number
	else:
		engine.state.players[pid].combat_damaged_turn = engine.state.turn_number
		if source != null:
			engine.state.players[pid].struck_by_turn.append(source.object_id)
			if engine.is_creature_now(source):
				engine.state.players[pid].bitten_by[Query.called(source).to_lower()] = true
				var looks := engine.layers.snapshot(engine.state, source)
				engine.state.players[pid].struck_kinds[source.object_id] = Array(looks["subtypes"]) + (["*"] if bool(looks["every_type"]) else [])
	## Combat damage to the player with the initiative takes it (CR 725.2).
	if combat and source != null and engine.state.initiative_id == pid and source.controller_id != pid:
		KeywordActions.take_initiative(engine, source.controller_id)
	if combat and source != null and _def(source) != null:
		var mine: PlayerState = engine.state.players[source.controller_id]
		var parts := _def(source).type_line.split("—")
		var words: Array = Array(parts[0].strip_edges().split(" ", false))
		if parts.size() > 1:
			words.append_array(Array(parts[1].strip_edges().split(" ", false)))
		for w in words:
			if not mine.combat_damagers_types.has(str(w)):
				mine.combat_damagers_types.append(str(w))


## Start of a new turn: the per-turn flags reset.
func on_new_turn() -> void:
	_day_night_turn()
	## (goaded "until your next turn", CR 701.15a: also when its untap step is skipped)
	for gid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		if _obj(int(gid)) != null:
			_obj(int(gid)).goaded_by.erase(engine.state.active_player_id)
	engine.state.helpers.clear()
	engine.state.creatures_died_this_turn = 0
	engine.state.deaths_this_turn = []
	engine.state.goes_instead = []
	RulesEngine.CostChanges.on_new_turn(engine.state)
	engine.state.counters_this_turn = []
	AbilityExecutor.DipperEffects.MerlinEffects.turn_over(engine.state)
	engine.state.resolved_this_turn = {}
	engine.state.died_this_turn = 0
	engine.state.turn_seq = engine.state.log.seq()
	engine.state.left_defs.clear()
	engine.state.cast_entries.clear()
	engine.state.attacks_this_turn = []
	engine.state.blocks_this_turn = []
	engine.state.monarch_was = engine.state.monarch_id
	engine.state.entered_last_turn = engine.state.entered_this_turn
	engine.state.entered_this_turn = []
	if engine.state.active_player_id >= 0 and engine.state.active_player_id < engine.state.players.size():
		engine.state.players[engine.state.active_player_id].turns_taken += 1
	if not engine.state.puppets.is_empty() or not engine.state.puppet_orders.is_empty():
		RulesEngine.Puppets.on_new_turn(engine)
	var cast_total := 0
	var cast_most := 0
	for cp in engine.state.players:
		cast_total += cp.spells_this_turn.size()
		cast_most = maxi(cast_most, cp.spells_this_turn.size())
	engine.state.spells_last_turn_total = cast_total
	engine.state.spells_last_turn_most = cast_most
	for p in engine.state.players:
		p.damaged_this_turn = false
		p.damage_this_turn = 0
		p.combat_damagers_types = []
		p.draws_this_turn = 0
		p.drew_in_draw_step = false
		p.nonland_entered_this_turn = 0
		p.hurt_by_turn = []
		p.struck_by_turn = []
		p.struck_kinds = {}
		p.graveyard_cards_turn = 0
		p.attacked_this_turn = false
		RulesEngine.Shields.new_turn(engine)
		p.life_gained_this_turn = 0
		p.life_as_turn_began = p.life
		p.untapped_lands_at_start = _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1).filter(func(i: Variant) -> bool:
			var land := _obj(int(i))
			return land != null and land.controller_id == p.player_id and not land.tapped and not land.phased_out and Query._matches(land, land, {"type": "land"})).size()
		p.hand_as_turn_began = engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, p.player_id).object_ids.size()
		p.life_lost_last_turn = p.life_lost_this_turn
		p.life_lost_this_turn = 0
		p.turn_facts = {}
		p.zone_plays = []
		p.permanents_left_this_turn = 0
		p.descended_this_turn = false
		p.sacrificed_this_turn = []
		p.mana_spent_spells_turn = 0
		p.spells_this_turn = []
		p.spells_cast = []


## Day and night (CR 726): it becomes day when a daybound permanent appears and it's neither; each turn, if it's
## day and last turn's active player cast no spells it becomes night, and if it's night and they cast two or more it
## becomes day. Daybound / nightbound permanents transform to match (CR 702.145).
func _day_night_turn() -> void:
	var st := engine.state
	var n := st.players.size()
	if n == 0:
		return
	if st.day_night == "":
		if not _bound_permanents().is_empty():
			st.day_night = "day"
		return
	var prev := (st.active_player_id - 1 + n) % n
	var cast := (st.players[prev].spells_this_turn as Array).size()
	if st.day_night == "day" and cast == 0:
		make_it("night")
	elif st.day_night == "night" and cast >= 2:
		make_it("day")
	else:
		sync_day_night()


## "It becomes day." / "It becomes night." (CR 726.2)
func make_it(which: String) -> void:
	var was := engine.state.day_night
	engine.state.day_night = which
	sync_day_night()
	## "Whenever day becomes night or night becomes day": each player's permanents that watch it, not the first time it becomes day or night
	if was != "" and which != was and engine.triggers != null:
		for pid in engine.state.players.size():
			engine.triggers.fire_player_event(engine, "DAY_NIGHT_CHANGED", pid, {})


func _bound_permanents() -> Array:
	var out: Array = []
	for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
		var o := _obj(int(oid))
		var d := _def(o)
		var fd: CardDefinition = o.front_def if o != null and o.front_def is CardDefinition else d
		if d != null and (d.kw().has("daybound") or d.kw().has("nightbound") or (fd != null and fd.kw().has("daybound"))):
			out.append(o)
	return out


## Daybound faces up while it's day, nightbound faces up while it's night.
func sync_day_night() -> void:
	var st := engine.state
	if st.day_night == "":
		if not _bound_permanents().is_empty():
			st.day_night = "day"
		else:
			return
	for o in _bound_permanents():
		var d := _def(o)
		var is_night_face := d.kw().has("nightbound")
		if (st.day_night == "night") != is_night_face:
			KeywordActions.transform(engine, o)


## Speed (CR 702.179): a player with a "start your engines!" permanent has speed 1 or more; once each of their
## turns, when an opponent loses life, it goes up by 1 (to 4 at most). Called by state-based checks.
func update_speed() -> void:
	var st := engine.state
	for p in st.players:
		if p.speed == 0:
			for oid in _zone_ids(EngineEnums.ZoneId.BATTLEFIELD, -1):
				var o := _obj(int(oid))
				if o != null and o.controller_id == p.player_id and _def(o) != null and _def(o).kw().has("start_your_engines"):
					p.speed = 1
					break
	var me: PlayerState = st.players[st.active_player_id] if st.active_player_id >= 0 and st.active_player_id < st.players.size() else null
	if me == null or me.speed <= 0 or me.speed >= 4 or me.speed_turn == st.turn_number:
		return
	for p2 in st.players:
		if p2.player_id != me.player_id and p2.life_lost_this_turn > 0:
			me.speed += 1
			me.speed_turn = st.turn_number
			return


## The first card a player draws each turn: miracle (CR 702.94).
func on_drawn(pid: int, card: GameObject) -> void:
	if card == null:
		return
	engine.state.players[pid].draws_this_turn += 1
	if engine.state.players[pid].draws_this_turn != 1:
		return
	var d := _def(card)
	if d == null or not kw_of(card).has("miracle"):
		return
	var fx := AbilityEffect.new()
	fx.kind = &"MIRACLE"
	fx.params = {"object_id": card.object_id}
	engine.put_synthetic(null, pid, [fx], {}, card.object_id)


## Goaded creatures that can attack must (CR 701.15b). Returns `ids` with them added.
func with_goaded(pid: int, ids: Array, legal: Array) -> Array:
	var out := ids.duplicate()
	for oid in legal:
		var o := _obj(int(oid))
		## Goaded (CR 701.15b) by an effect, or by an Aura on it: "Enchanted creature gets +2/+2 and is goaded." (Psychic Impetus)
		var by_aura := o != null and engine.layers != null and not engine.layers.attached_specs(engine.state, o, "goaded").is_empty()
		if o != null and (is_goaded(engine.state, o) or by_aura or engine.CombatRules.has(engine, o, "goaded")) and not out.has(int(oid)):
			out.append(int(oid))
	return out


## Whether an effect goads the creature now: until that player's next turn, or while a longer one lasts.
static func is_goaded(st: GameState, o: GameObject) -> bool:
	if not o.goaded_by.is_empty():
		return true
	for live in o.marks.get("goaded_while", []):
		## ("for as long as they control it")
		if (live as Dictionary).has("under"):
			if o.controller_id == int(live["under"]):
				return true
			continue
		if (live as Dictionary).is_empty() or not Lasting.over(st, live, o.object_id):
			return true
	return false
