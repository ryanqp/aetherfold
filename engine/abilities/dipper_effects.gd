extends "res://engine/abilities/doing.gd"
## Carries out what DipperRows and DipperLines (engine/cards/) say. Effect kinds:
##   HUE_PAIR {n, spend_only}   n mana of one color and n of another one
##   LAND_SHIFT              every land of a type you choose is a basic land type you choose this turn
##   SPARE {target}          the next time it would be destroyed this turn it stays, with the damage on it gone
##   CLOAK_OWN               any number of your face-up creatures with disguise are cloaked
##   BEND {n, link}          its controller may waterbend {n}
##   INCUBATES {n, times}    incubate n that many times
##   DREADS {n, counters}    manifest dread n times, then that many +1/+1 counters on each of those
##   MOVE_AURA {target}      that Aura goes onto another creature or land, whichever it's on
##   SWAP_TEXT {a, b}        ~ (as it enters) and a creature its controller chooses, or targets a and b for as long as ~ stays, exchange text boxes
##   ONTO_PLAYER             ~ goes onto a player its controller chooses
##   DRAW_GAME               nobody wins
##   NOTHING                 nothing more than its cost
##   FORM_BANDS              which of the attackers just declared attack together (engine/combat/bands.gd)
##   BLOCK_BOSS{combat}      "You choose which creatures block this turn (this combat) and how those creatures block." (RulesEngine.block_boss)
##   WHO_ATTACKS             "You choose which creatures attack this turn.": asked as combat begins; the player whose turn it is still says what they attack
##   SOME_BLOCK              "Choose any number of creatures. They block this turn if able."
##   FLASH_HOME              "Return those cards to the battlefield under their owner's control, then exile them again."
##   HOST_MANA               mana equal to the mana cost of what ~ is attached to
##   DRESS                   ~ may go onto a creature its controller chooses (as it's turned face up)
##   FADE                    "For each creature, its controller sacrifices a permanent of their choice unless they pay {1}."
##   FAST_STEP {n}           its controller may skip this turn's draw step to gain n life (asked by TurnRules.offers_skip)
##   NAME_GOAD               a creature name is chosen for ~, and every creature with one of the names chosen for it is goaded
##   PALE {target}           that land makes colorless mana instead of white from now on (TapMana)
##   STRIP {n, target}       up to n counters, of any kinds, come off that permanent or player
##   UNMASK                  the cards exiled with ~ are turned face up, and spells with their names are countered
##   LAND_GUARD {target}     counters that spell if it would destroy a land you control
##   REVERSE                 turns are taken in the other direction from now on
## `pay_bend` and `can_bend`: a waterbend cost paid as something resolves (CR 701.67). `dressed`, `entered`, `swap_text`: called by the engine.
## No class_name: preload it (SiskinEffects.DipperEffects).

const MerlinEffects := preload("res://engine/abilities/merlin_effects.gd")
const Rooms := preload("res://engine/keywords/rooms.gd")
const Lasting := preload("res://engine/layers/lasting.gd")
const KINDS := ["DRESS", "FADE", "FAST_STEP", "NAME_GOAD", "PALE", "STRIP", "UNMASK", "HOST_MANA", "LAND_GUARD", "HUE_PAIR", "LAND_SHIFT", "SPARE", "CLOAK_OWN", "BEND", "INCUBATES", "DREADS", "MOVE_AURA", "SWAP_TEXT", "ONTO_PLAYER", "DRAW_GAME", "NOTHING", "REVERSE", "BLOCK_BOSS", "WHO_ATTACKS", "SOME_BLOCK", "FLASH_HOME", "FORM_BANDS"]
const BASICS := ["Plains", "Island", "Swamp", "Mountain", "Forest"]
const LAND_SORTS := ["Cave", "Desert", "Gate", "Lair", "Locus", "Mine", "Planet", "Power-Plant", "Sphere", "Tower", "Town", "Urza's"]


static func handles(kind: String) -> bool:
	return kind in KINDS or MerlinEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if MerlinEffects.handles(str(fx.kind)):
		MerlinEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"HUE_PAIR":
			var hues: Array = []
			var best := _wanted_hues(engine, pid)
			for i in 2:
				var open := Array(HUES).filter(func(h: String) -> bool: return not hues.has(h))
				var got: Dictionary = ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Two mana of which color?" if i == 0 else "And two mana of which other color?",
					open.map(func(h: String) -> Dictionary: return {"value": HUES.find(h), "label": HUE_NAMES[HUES.find(h)], "detail": ""}))
				if got.s == "paused":
					return
				hues.append(HUES[int(got.value)] if got.s == "picked" else str(best.filter(func(h: String) -> bool: return not hues.has(h))[0]))
			var made := "".join(PackedStringArray(hues.map(func(h: String) -> String: return ("{%s}" % h).repeat(int(p["n"])))))
			_do(ex, engine, entry, source, "ADD_MANA", {"mana": made, "spend_only": p["spend_only"]})
		"HOST_MANA":
			_host_mana(ex, engine, entry, source, key)
		"PALE":
			var plain := _target(engine, entry, p)
			if plain != null and plain.zone == BF:
				plain.marks["pale"] = true
				st.pale_lands = true
		"FAST_STEP":
			var fast := ex._ask_yes_no(engine, entry, pid, key, "Skip your draw step and gain %d life?" % int(p["n"]))
			if fast.s == "paused":
				return
			if fast.s != "picked" or bool(fast.value):
				(st.players[pid] as PlayerState).skips.append({"what": "DRAW", "turn": st.turn_number})
				_do(ex, engine, entry, source, "GAIN_LIFE", {"n": int(p["n"])})
		"DRESS":
			var me: GameObject = st.objects.get(entry.source_id)
			if me == null or me.zone != BF:
				return
			var wearers := _bf(engine).filter(func(o: GameObject) -> bool: return o != me and engine.is_creature_now(o) and AbilityExecutor.AttachEffects.may_be_on(engine, me, o.object_id))
			var mine := wearers.filter(func(o: GameObject) -> bool: return o.controller_id == pid)
			var on: Variant = _pick(ex, engine, entry, pid, key, "Attach it to which creature?", wearers, true, _best(engine, mine if not mine.is_empty() else wearers))
			if on is GameObject:
				AbilityExecutor.AttachEffects.put_on(engine, me, (on as GameObject).object_id)
		"NAME_GOAD":
			var called: Variant = AbilityExecutor.NameEffects.ask(ex, engine, entry, pid, key, ex._name_of(engine, entry.source_id), {"type": "creature"})
			if called == null:
				return
			var names: Array = (source.marks.get("names", []) if source != null else []) as Array
			if str(called) != "" and not names.has(str(called)):
				names = names + [str(called)]
			if source != null:
				source.marks["names"] = names
			_tell(engine, pid, "%s is chosen." % str(called))
			var goaded := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and names.any(func(n: String) -> bool: return _like(o, o, {"name": n.to_lower()})))
			_do(ex, engine, entry, source, "GOAD", {"each": {"ids": _ids(goaded)}})
		"UNMASK":
			var known: Array = []
			for card in AbilityExecutor.PlayEffects._cards(ex, engine, entry, "WITH"):
				(card as GameObject).face_down = false
				(card as GameObject).marks.erase("looker")
				if (card as GameObject).definition is CardDefinition:
					known.append_array(Array(((card as GameObject).definition as CardDefinition).name.to_lower().split(" // ")))
			_tell(engine, pid, "Turned face up: %s." % ", ".join(PackedStringArray(known)))
			for e in (st.stack as MagicStack).entries.duplicate():
				var on_it := e as StackEntry
				var spell: GameObject = st.objects.get(on_it.object_id)
				if on_it.stack_id != entry.stack_id and spell != null and spell.definition is CardDefinition and not spell.face_down \
						and Array((spell.definition as CardDefinition).name.to_lower().split(" // ")).any(func(n: String) -> bool: return known.has(n)):
					engine.counter_entry(on_it.stack_id)
		"FADE":
			_fade(ex, engine, entry, source, key)
		"STRIP":
			_strip(ex, engine, entry, source, p, key)
		"LAND_GUARD":
			var aimed: StackEntry = AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(p["target"])]))
			if aimed != null and _breaks_land(engine, aimed, pid):
				_do(ex, engine, entry, source, "COUNTER_SPELL", {"target": p["target"]})
		"LAND_SHIFT":
			_land_shift(ex, engine, entry, source, key)
		"SPARE":
			var kept := _target(engine, entry, p)
			if kept != null and kept.zone == BF:
				var had: Array = kept.marks.get("spared", [])
				kept.marks["spared"] = [st.turn_number, (int(had[1]) if not had.is_empty() and int(had[0]) == st.turn_number else 0) + 1]
		"CLOAK_OWN":
			_cloak_own(ex, engine, entry, pid, key)
		"BEND":
			var n := ex._value(engine, entry, source, p.get("n", 1))
			var due := ManaCost.parse("{%d}" % n)
			var link := str(p.get("link", "bent"))
			if entry.choices.has(link):
				return
			var said := KeywordEffects._pay_question(ex, engine, entry, pid, key, "Waterbend {%d}? (Artifacts and creatures you tap help to pay for it.)" % n, can_bend(engine, pid, due, n))
			if said == "paused":
				return
			entry.choices[link] = said == "yes" and pay_bend(engine, pid, due, n)
		"INCUBATES":
			for _i in ex._value(engine, entry, source, p.get("times", 1)):
				_do(ex, engine, entry, source, "INCUBATE", {"n": p["n"]})
		"DREADS":
			var far: Dictionary = entry.ctx.get_or_add(key, {"i": 0, "ids": []})
			while int(far["i"]) < ex._value(engine, entry, source, p["n"]):
				var got_id := KeywordActions._manifest_dread(ex, engine, entry, "%s_%d" % [key, int(far["i"])])
				if got_id < 0:
					return
				far["i"] = int(far["i"]) + 1
				if got_id > 0:
					(far["ids"] as Array).append(got_id)
			for id in far["ids"]:
				var beast: GameObject = st.objects.get(int(id))
				if beast != null and beast.zone == BF:
					engine.add_counters(beast, "+1/+1", ex._value(engine, entry, source, p["counters"]), pid)
		"MOVE_AURA":
			var aura := _target(engine, entry, p)
			var host: GameObject = st.objects.get(aura.attached_to) if aura != null and aura.zone == BF else null
			if host == null:
				return
			var sorts: Array = ["creature", "land"].filter(func(k: String) -> bool: return _like(host, source, {"type": k}))
			var homes := _bf(engine).filter(func(o: GameObject) -> bool: return o != host and sorts.any(func(k: String) -> bool: return _like(o, source, {"type": k})) \
				and AbilityExecutor.AttachEffects.may_be_on(engine, aura, o.object_id))
			var home: Variant = _pick(ex, engine, entry, pid, key, "Attach %s to which one?" % ex._name_of(engine, aura.object_id), homes, false, _best(engine, homes, true))
			if home is GameObject:
				AbilityExecutor.AttachEffects.put_on(engine, aura, (home as GameObject).object_id)
		"SWAP_TEXT":
			if p.has("a"):
				var one := _target(engine, entry, p, "a")
				var two := _target(engine, entry, p, "b")
				if one != null and two != null and one != two and one.zone == BF and two.zone == BF and source != null and source.zone == BF:
					swap_text(engine, one, two, Lasting.start(engine, entry, {"while": "SOURCE"}))
				return
			if source == null:
				return
			var others := _bf(engine).filter(func(o: GameObject) -> bool: return o != source and engine.is_creature_now(o) and not o.face_down)
			var with: Variant = _pick(ex, engine, entry, pid, key, "Exchange text boxes with which creature?", others, true, null)
			if with is GameObject:
				source.marks["text_with"] = (with as GameObject).object_id
		"ONTO_PLAYER":
			if source == null or source.zone != BF:
				return
			var seats := _seats(engine, pid)
			var on := engine.next_opponent(pid)
			if source.attached_to != 0 and not seats.has(source.attached_to - TargetingManager.PLAYER_ID_BASE):
				return
			if seats.size() > 1:
				var who: Dictionary = ex._ask(engine, entry, pid, key, "Attach %s to which player?" % ex._name_of(engine, source.object_id),
					seats.map(func(s: int) -> Dictionary: return {"value": s, "label": str(st.players[s].name), "detail": ""}))
				if who.s == "paused":
					return
				if who.s == "picked":
					on = int(who.value)
			if source.attached_to != TargetingManager.PLAYER_ID_BASE + on:
				AbilityExecutor.AttachEffects.put_on(engine, source, TargetingManager.PLAYER_ID_BASE + on)
		"FORM_BANDS":
			_form_bands(ex, engine, entry, pid, key)
		"BLOCK_BOSS":
			st.block_bosses.append({"pid": pid, "turn": st.turn_number, "combat": st.combats_this_turn if bool(p.get("combat", false)) else 0})
		"WHO_ATTACKS":
			_who_attacks(ex, engine, entry, source, pid, key)
		"SOME_BLOCK":
			var herd := _by_worth(engine, _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o)), true)
			var some: Variant = []
			if engine.interactive_seats.has(pid):
				some = _pick_many(ex, engine, entry, pid, key, "Which creatures block this turn if able?", herd, herd.size())
				if some == null:
					return
			for one in some:
				_do(ex, engine, entry, source, "PUMP", {"power": 0, "toughness": 0, "keywords": ["Must block"], "duration": "END_OF_TURN", "each": {"ids": [(one as GameObject).object_id]}})
		"FLASH_HOME":
			var before: Array = (entry.ctx.get("landed_ids", []) as Array).duplicate()
			_do(ex, engine, entry, source, "RETURN_MOVED", {"from": "EXILE", "to": "BATTLEFIELD"})
			var again: Array = []
			for id in entry.ctx.get("landed_ids", []):
				var back: GameObject = st.objects.get(int(id))
				if not before.has(id) and back != null and back.zone == BF:
					var out_again: GameObject = st.zones.move(back.object_id, EX, back.owner_id)
					if out_again != null:
						again.append(out_again.object_id)
			entry.ctx["moved_ids"] = again
		"REVERSE":
			st.turn_way = -st.turn_way
			_tell(engine, pid, "The turn order is reversed.")
		"DRAW_GAME":
			_tell(engine, pid, "The game is a draw.")
			st.ended = true
			st.winners = []
			st.mode = EngineEnums.EngineMode.GAME_OVER
			st.log.append(EngineEnums.EventType.GAME_OVER, pid, {winners = [], drawn = true})


## "For each creature, its controller sacrifices a permanent of their choice unless they pay {1}.": everyone says first what they pay and give up,
## in turn order, then it all happens (CR 101.4).
static func _fade(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _source: GameObject, key: String) -> void:
	var paid := {}
	var given := {}
	for seat in _seats(engine, engine.state.active_player_id):
		var due := _creatures(engine, seat).size()
		if due == 0:
			continue
		var can := due
		while can > 0 and not engine.can_afford(seat, ManaCost.parse("{%d}" % can)):
			can -= 1
		var n := can
		if can > 0:
			var said: Dictionary = ex._ask(engine, entry, seat, "%s_pay_%d" % [key, seat], "Pay {1} for how many of your %d creatures? You sacrifice a permanent for each of the others." % due,
				_numbers(0, can))
			if said.s == "paused":
				return
			if said.s == "picked":
				n = int(said.value)
		paid[seat] = n
		var all := _of(engine, seat).filter(func(o: GameObject) -> bool: return engine.can_be_sacrificed(o))
		var owed := mini(due - n, all.size())
		var gone: Variant = _by_worth(engine, all, false).slice(0, owed)
		if engine.interactive_seats.has(seat) and owed < all.size():
			gone = _pick_many(ex, engine, entry, seat, "%s_give_%d" % [key, seat], "Sacrifice which permanent?", all, owed, true)
			if gone == null:
				return
		given[seat] = _ids(gone)
	var lost: Array = []
	for seat in paid:
		if int(paid[seat]) > 0:
			engine.pay_now(int(seat), ManaCost.parse("{%d}" % int(paid[seat])))
		lost.append_array(given[seat])
	for id in lost:
		if engine.state.objects.has(int(id)) and (engine.state.objects[int(id)] as GameObject).zone == BF:
			engine.state.zones.sacrifice(int(id))


## "Remove up to five counters from target artifact, creature, planeswalker, or opponent."
static func _strip(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary, key: String) -> void:
	var pid := entry.controller_id
	var aim := int(entry.targets[int(p["target"])])
	var seat := TargetingManager.decode_player(aim)
	var thing: GameObject = engine.state.objects.get(aim) if seat < 0 else null
	if seat < 0 and (thing == null or thing.zone != BF):
		return
	var left := {}
	if thing != null:
		left = thing.counters.duplicate()
	else:
		var who: PlayerState = engine.state.players[seat]
		left = {"poison": who.poison, "energy": who.energy, "experience": who.experience, "rad": who.rad}
	var good := thing != null and thing.controller_id != pid
	var bad := ["-1/-1", "stun", "poison", "rad", "-0/-1", "-1/-0", "bounty", "finality"]
	var off := {}
	for i in int(p["n"]):
		var kinds := left.keys().filter(func(k: Variant) -> bool: return int(left[k]) > 0)
		if kinds.is_empty():
			break
		var said: Dictionary = ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Remove which counter? (%d of up to %d)" % [i + 1, int(p["n"])], range(kinds.size()).map(func(j: int) -> Dictionary:
			return {"value": j, "label": str(kinds[j]), "detail": "%d left" % int(left[kinds[j]])}), true)
		if said.s == "paused":
			return
		if said.s == "declined":
			break
		var one := str(kinds[int(said.value)]) if said.s == "picked" else ""
		if one == "":
			## (what helps them goes, what hurts them stays; the other way round on your own)
			var wanted := kinds.filter(func(k: Variant) -> bool: return bad.has(str(k)) != (good or seat >= 0))
			if wanted.is_empty():
				break
			one = str(wanted[0])
		left[one] = int(left[one]) - 1
		off[one] = int(off.get(one, 0)) + 1
	for name in off:
		if thing != null:
			_do(ex, engine, entry, source, "REMOVE_COUNTERS", {"name": name, "n": int(off[name]), "each": {"ids": [thing.object_id]}})
		else:
			var them: PlayerState = engine.state.players[seat]
			them.set(str(name), maxi(0, int(them.get(str(name))) - int(off[name])))


## Cumulative upkeep paid with cards from graveyards, `each` from a single one, once for every age counter (CR 702.24): null while it's being asked.
static func yard_toll(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, each: int, times: int, called: String) -> Variant:
	var room := 0
	for s in engine.state.players.size():
		room += _in(engine, GY, s).size() / each
	if room < times:
		return false
	var said := KeywordEffects._pay_question(ex, engine, entry, pid, "yards", "Cumulative upkeep for %s: put %d cards from a single graveyard on the bottom of their owner's library%s? (No sacrifices it.)" % [
		called, each, "" if times == 1 else ", %d times" % times], true)
	if said == "paused":
		return null
	if said != "yes":
		return false
	var gone: Array = []
	for t in times:
		var together: Array = []
		for i in each:
			var open: Array = []
			for s in engine.state.players.size():
				var there := _in(engine, GY, s).filter(func(o: GameObject) -> bool: return not gone.has(o) and not together.has(o))
				if (together.is_empty() and there.size() >= each) or (not together.is_empty() and (together[0] as GameObject).owner_id == s):
					open.append_array(there)
			var theirs := open.filter(func(o: GameObject) -> bool: return o.owner_id != pid)
			var auto := _best(engine, theirs) if not theirs.is_empty() else _best(engine, open, false)
			var one: Variant = _pick(ex, engine, entry, pid, "yard_%d_%d" % [t, i], "Put which card on the bottom of its owner's library? (%d of %d from one graveyard)" % [i + 1, each], open, false, auto)
			if one is String:
				return null
			if one == null:
				return false
			together.append(one)
		gone.append_array(together)
	for card in gone:
		engine.put_library_bottom((card as GameObject).object_id, (card as GameObject).owner_id)
	return true


## "add mana equal to enchanted permanent's mana cost": generic mana is that much colorless, of a hybrid symbol one half is chosen (CR 106.8, 106.10)
static func _host_mana(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var host: GameObject = engine.state.objects.get(source.attached_to) if source != null else null
	if host == null or host.face_down or not (host.definition is CardDefinition):
		return
	var made := ""
	var i := 0
	for sym in RegEx.create_from_string("\\{([^}]+)\\}").search_all((host.definition as CardDefinition).mana_cost.to_upper()):
		var one := sym.get_string(1)
		i += 1
		if one.is_valid_int():
			made += "{C}".repeat(int(one))
		elif one == "S":
			made += "{C}"
		elif one in ["W", "U", "B", "R", "G", "C"]:
			made += "{%s}" % one
		elif one.contains("/"):
			var halves := Array(one.split("/")).filter(func(h: String) -> bool: return h != "P")
			var number: Array = halves.filter(func(h: String) -> bool: return h.is_valid_int())
			if number.is_empty():
				made += "{%s}" % "|".join(PackedStringArray(halves))
				continue
			var hue := str(halves.filter(func(h: String) -> bool: return not h.is_valid_int())[0])
			var plain := "{C}".repeat(int(number[0]))
			var got: Dictionary = ex._ask(engine, entry, entry.controller_id, "%s_%d" % [key, i], "Which half of {%s}?" % one,
				[{"value": 0, "label": plain, "detail": ""}, {"value": 1, "label": "{%s}" % hue, "detail": ""}])
			if got.s == "paused":
				return
			made += "{%s}" % hue if got.s == "picked" and int(got.value) == 1 else plain
	if made != "":
		_do(ex, engine, entry, source, "ADD_MANA", {"mana": made})


## Whether a spell would destroy a land of that player's: what it says it destroys, as things are now.
static func _breaks_land(engine: RulesEngine, spell: StackEntry, pid: int) -> bool:
	var src: GameObject = engine.state.objects.get(spell.object_id)
	var doomed := func(o: GameObject) -> bool:
		return o != null and o.zone == BF and o.controller_id == pid and Query._matches(o, o, {"type": "land"}) and not engine.has_keyword(o, "Indestructible")
	for raw in spell.effects:
		var fx := raw as AbilityEffect
		if fx == null:
			continue
		if str(fx.kind) == "DESTROY":
			var slots: Array = range(spell.targets.size()) if fx.params.has("each_target") else [int(fx.params.get("target", -1))]
			for i in slots:
				if int(i) >= 0 and int(i) < spell.targets.size() and doomed.call(engine.state.objects.get(int(spell.targets[int(i)]))):
					return true
		elif str(fx.kind) == "DESTROY_ALL":
			for o in engine.executor._each(engine, spell, src, fx.params.get("query", {})):
				if doomed.call(o):
					return true
	return false


const HUES := ["W", "U", "B", "R", "G"]
const HUE_NAMES := ["White", "Blue", "Black", "Red", "Green"]


## The colors a player's hand asks for, the most wanted first.
static func _wanted_hues(engine: RulesEngine, pid: int) -> Array:
	var asked := {}
	for h in HUES:
		asked[h] = 0
	for o in _in(engine, HAND, pid):
		for h in HUES:
			asked[h] += str((o as GameObject).definition.mana_cost).count(h)
	var out := Array(HUES).duplicate()
	out.sort_custom(func(a: String, b: String) -> bool: return int(asked[a]) > int(asked[b]))
	return out


static func _land_shift(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, key: String) -> void:
	var pid := entry.controller_id
	var sorts: Array = BASICS + LAND_SORTS
	## (a bot takes the type its rivals have the most of, and makes it one they have the least of)
	var count := func(sub: String) -> int:
		return _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id != pid and _like(o, source, {"type": "land", "subtype": sub})).size()
	var from := str(sorts[0])
	for s in sorts:
		if int(count.call(str(s))) > int(count.call(from)):
			from = str(s)
	var first: Dictionary = ex._ask(engine, entry, pid, key + "_a", "Which lands change?", range(sorts.size()).map(func(i: int) -> Dictionary: return {"value": i, "label": str(sorts[i]), "detail": ""}))
	if first.s == "paused":
		return
	if first.s == "picked":
		from = str(sorts[int(first.value)])
	var to := str(BASICS[0])
	for b in BASICS:
		if int(count.call(str(b))) < int(count.call(to)):
			to = str(b)
	var second: Dictionary = ex._ask(engine, entry, pid, key + "_b", "Each %s becomes which basic land type?" % from,
		range(BASICS.size()).map(func(i: int) -> Dictionary: return {"value": i, "label": str(BASICS[i]), "detail": ""}))
	if second.s == "paused":
		return
	if second.s == "picked":
		to = str(BASICS[int(second.value)])
	_tell(engine, pid, "Each %s is a %s until end of turn." % [from, to])
	_do(ex, engine, entry, source, "PUMP", {"each": {"type": "land", "subtype": from}, "power": 0, "toughness": 0, "keywords": [], "duration": "END_OF_TURN", "change": {"land_set": [to]}})


static func _cloak_own(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, key: String) -> void:
	var st := engine.state
	var mine := _creatures(engine, pid).filter(func(o: GameObject) -> bool: return not o.face_down and engine.kw.kw_of(o).has("disguise"))
	var chosen: Variant = _pick_many(ex, engine, entry, pid, key, "Cloak which of your creatures with disguise?", mine, mine.size())
	if chosen == null:
		return
	var pile: Array = []
	for o in chosen:
		var out: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
		if out != null and out.zone == EX and not out.is_token:
			pile.append(out)
	st.rng.shuffle(pile)
	for o in pile:
		st.entering_face_down = true
		var back: GameObject = st.zones.move((o as GameObject).object_id, BF, pid)
		st.entering_face_down = false
		if back != null and back.zone == BF:
			back.face_down = true
			back.cast_mode = "cloak"


# --- Waterbending as something resolves -------------------------------------------------------------------------------------------------------

static func can_bend(engine: RulesEngine, pid: int, cost: ManaCost, n: int) -> bool:
	return engine.kw.cover_waterbend(pid, null, cost, n, false, true) != cost


static func pay_bend(engine: RulesEngine, pid: int, cost: ManaCost, n: int) -> bool:
	var left: ManaCost = engine.kw.cover_waterbend(pid, null, cost, n)
	if left == cost or (not left.is_zero() and not engine.pay_now(pid, left)):
		return false
	AbilityExecutor.HemEffects.NookEffects.bent(engine, pid, "WATERBENDS")
	return true


# --- Text boxes and shapes --------------------------------------------------------------------------------------------------------------------

## Two creatures exchange what their text boxes say (layer 3, CR 612.6): each keeps its name, cost, types, color, power and toughness.
static func swap_text(engine: RulesEngine, one: GameObject, two: GameObject, lasts: Dictionary) -> void:
	var a := one.definition as CardDefinition
	var b := two.definition as CardDefinition
	if a == null or b == null:
		return
	_wear(one, _with_text(a, b), lasts)
	_wear(two, _with_text(b, a), lasts)
	_tell(engine, one.controller_id, "%s and %s exchange text boxes." % [a.name, b.name])


static func _with_text(own: CardDefinition, giver: CardDefinition) -> CardDefinition:
	var out := Rooms.copiable(own).copy_def()
	out.oracle_text = OracleIr.normalize(giver).replace("~", own.name)
	out.abilities = giver.abilities.duplicate()
	out.keywords = giver.keywords.duplicate()
	return out


static func _wear(o: GameObject, def: CardDefinition, lasts: Dictionary) -> void:
	var own := o.definition as CardDefinition
	if o.printed_def == null:
		o.printed_def = own
	if not lasts.is_empty():
		if not o.marks.has("copy_revert"):
			o.marks["copy_revert"] = own
		o.marks["copy_lasts"] = lasts
	o.definition = def


## A permanent that just landed, before anything triggers on it. (Deadpool: it enters with the other text box)
static func entered(engine: RulesEngine, o: GameObject) -> void:
	MerlinEffects.entered(engine, o)
	if not o.marks.has("text_with"):
		return
	var other: GameObject = engine.state.objects.get(int(o.marks["text_with"]))
	o.marks.erase("text_with")
	if other != null and other.zone == BF and other != o:
		swap_text(engine, o, other, {})


## "Enchanted creature is a copy of the chosen creature.": of what that was as the Aura entered, for as long as it's on this one.
static func dressed(engine: RulesEngine) -> void:
	for pair in RulesEngine.RuleWords.standing(engine.state, "wears_chosen"):
		var aura: GameObject = pair[0]
		if not aura.marks.has("model_def"):
			var id := int(aura.marks.get("chosen_object", 0))
			var model: GameObject = engine.state.objects.get(id)
			if model == null:
				model = engine.as_it_left(id).get("old")
			if model == null or not (model.definition is CardDefinition):
				continue
			aura.marks["model_def"] = Rooms.copiable(model.definition)
		var host: GameObject = engine.state.objects.get(aura.attached_to)
		if host == null or host.zone != BF or host.face_down or not (host.definition is CardDefinition) or int(aura.marks.get("dressed_host", 0)) == host.object_id:
			continue
		aura.marks["dressed_host"] = host.object_id
		var entry := StackEntry.new()
		entry.controller_id = aura.controller_id
		entry.source_id = aura.object_id
		_wear(host, (aura.marks["model_def"] as CardDefinition).copy_def(), Lasting.start(engine, entry, {"while": "ATTACHED"}))
		Rooms.settle(host)


## Asks a question about something as it happens (KeywordRules.does_at_once).
const ASKS := ["ONTO_PLAYER", "CHOOSE_TYPE", "DRESS", "CHOOSE_AS", "PICK_EXILED"]


## CR 702.22c: asked again until nobody is left who could join one, or the player is done.
static func _form_bands(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, key: String) -> void:
	var cs := engine.state.combat as CombatState
	while cs != null:
		var free: Array = RulesEngine.Bands.unbanded(engine, cs)
		if free.is_empty():
			return
		var round_no := int(entry.ctx.get("band_round", 0))
		var some: Variant = _pick_many(ex, engine, entry, pid, "%s_%d" % [key, round_no], "Attack as a band? Choose its creatures: those with banding, and up to one without it (or none, to attack one by one)",
			free.map(func(i: int) -> GameObject: return engine.state.objects.get(i)), free.size())
		if some == null:
			return
		if (some as Array).size() < 2:
			return
		entry.ctx["band_round"] = round_no + 1
		if not RulesEngine.Bands.add(engine, cs, _ids(some)):
			_tell(engine, pid, "Those creatures can't be a band: all but one of them need banding, and they have to attack the same player.")


## "While you're searching your library, you may cast ~ from your library." (static `cast_in_search`, Panglacial Wurm): asked before the search
## finds its cards, while the player looks through the library (CR 601.3e). True while the player is still being asked.
static func cast_in_search(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> bool:
	var p := fx.params
	match str(fx.kind):
		"SEARCH":
			if not str(p.get("whose", "CONTROLLER")) in ["CONTROLLER", "YOU"] or not (p.get("zones", ["LIBRARY"]) as Array).has("LIBRARY"):
				return false
		"SEEK":
			if not (p.get("zones", []) as Array).has("LIBRARY"):
				return false
	if engine.state.players.all(func(s: PlayerState) -> bool: return not _in(engine, LIB, s.player_id).any(_cast_as_searched)):
		return false
	var pid := ex._acting_player(entry, fx)
	var link := "searched_%d_%d" % [entry.cursor, pid]
	for card in _in(engine, LIB, pid).filter(_cast_as_searched):
		var key := "%s_%d" % [link, (card as GameObject).object_id]
		if entry.ctx.has(key) or not engine.can_afford(pid, ManaCost.parse((card.definition as CardDefinition).mana_cost)):
			continue
		var ans := ex._ask_yes_no(engine, entry, pid, key, "You're searching your library: cast %s from it?" % ex._name_of(engine, card.object_id))
		if ans.s == "paused":
			return true
		if ans.s == "auto" or (ans.s == "picked" and int(ans.value) == 1):
			if RulesEngine.PlayEffects._cast_one(ex, engine, entry, pid, card.object_id, {"pay": true}) == "paused":
				return true
		entry.ctx[key] = true
	return false


static func _cast_as_searched(o: GameObject) -> bool:
	return o.definition is CardDefinition and KeywordRules.static_of(o.definition as CardDefinition, "cast_in_search", null) != null


## "If ~ is your commander, choose a color before the game begins. ~ is the chosen color.": the color its deck needs (CommanderValidator).
static func paint_commanders(engine: RulesEngine) -> void:
	for seat in engine.state.players:
		var rows: Array = engine.state.objects.values().filter(func(o: GameObject) -> bool: return o.owner_id == seat.player_id and o.definition is CardDefinition and not o.is_commander) \
			.map(func(o: GameObject) -> Dictionary: return {"color_identity": Array((o.definition as CardDefinition).color_identity)})
		for cid in seat.commander_ids:
			var chief: GameObject = engine.state.objects.get(cid)
			if chief == null or KeywordRules.static_of(chief.definition as CardDefinition, "commander_hue", null) == null:
				continue
			var hue := CommanderValidator.hue_needed(rows, PackedStringArray(engine.commander_identity(seat.player_id)))
			if hue == "":
				continue
			var def := (chief.definition as CardDefinition).copy_def()
			def.colors = PackedStringArray([hue])
			def.color_identity = PackedStringArray([hue])
			chief.definition = def
			chief.chosen_color = hue


## "You choose which creatures attack this turn." (Master Warcraft)
static func _who_attacks(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String) -> void:
	var st := engine.state
	var them := st.active_player_id
	if them == pid:
		return
	if st.step < EngineEnums.Step.BEGIN_COMBAT:
		_do(ex, engine, entry, source, "LATER", {"step": "BEGIN_COMBAT", "this_turn": true, "ability": _next_time([{"kind": "WHO_ATTACKS", "params": {}}])})
		return
	var herd := _by_worth(engine, engine.legal_attacker_ids(them).map(func(i: int) -> GameObject: return st.objects.get(i)), false)
	var some: Variant = []
	if engine.interactive_seats.has(pid):
		some = _pick_many(ex, engine, entry, pid, key, "Which of %s's creatures attack this turn? (No others do.)" % st.players[them].name, herd, herd.size())
		if some == null:
			return
	var turns: int = st.players[them].turns_taken - 1
	st.orders.append({"who": them, "turns": turns, "ids": _ids(some), "rule": {"must": "attack"}})
	st.orders.append({"who": them, "turns": turns, "but": _ids(some), "rule": {"no_attack": true}})


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		## ("the life you lost when it entered")
		"LIFE_THEN":
			## (~ is gone by then: what it knew as it left)
			var left := engine.as_it_left(int(entry.ctx.get("object_id", entry.source_id)))
			var it: GameObject = left["old"] if left.has("old") else source
			return int(it.marks.get("life_lost", 0)) if it != null else 0
	return MerlinEffects.value(ex, engine, entry, source, d)
