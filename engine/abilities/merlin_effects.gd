extends "res://engine/abilities/doing.gd"
## Carries out what MerlinRows and MerlinLines (engine/cards/) say. Effect kinds:
##   TWO_HUES                two colors are chosen for ~ (marks.hues)
##   TWO_LANDS               two basic land types are chosen for ~: the first (marks.land_first) turns into the second (marks.land_second)
##   LIFE_IN {most}          its controller pays any amount of life as ~ enters (marks.life_in)
##   EAT_IN {query}          its controller sacrifices any number of those as ~ enters (marks.eaten_in)
##   DRAW_SHORT {n, life}    each player may draw up to n cards, and gains that much life for each one they don't draw
##   CATCH_UP                each player draws up to the size of the largest hand
##   OLD_WOUNDS {n}          ~ deals n damage to each opponent and planeswalker it has dealt damage to this game
##   GIVE_UP {n, no_yard}    its controller exiles n things: permanents they control, cards in their hand or graveyard (or not those)
##   NOTE_LIFE               its controller's life total is noted for ~ (marks.life_in)
##   MARK_ONE {name, query}  a counter of that name on one such permanent its controller chooses
##   TWO_NAMES               as ~ enters, you and an opponent each name a card other than a basic land (marks.names, query `named_here`)
##   EACH_SAYS {among}       as ~ enters, each player chooses one of these words (marks.said, query `said`)
##   OUT_IN {query}          as ~ enters, exile any number of such cards from your graveyard ("exiled with ~")
##   TAP_IN {rad}            as ~ enters, it may enter tapped; its controller then gets that many rad counters
##   LIE_LOW {n}             the card that died goes from the graveyard into exile with n time counters on it, suspended
##   OUT_MARKED {target, name}  that permanent goes into exile with a counter of that name on it
##   HURT_BOTH {target}      ~ deals an amount of damage of your choice to you and to that creature; it can't be prevented
##   WARD_OFF {target}       you and that permanent gain protection from the player chosen for ~ until end of turn
##   SHARED_TYPE             as ~ enters, a card type two of the cards exiled with it have is chosen (chosen_type)
##   FREE_KIND               the next spell of that type its controller casts this turn can be cast without paying its mana cost
##   FALLOUT                 until the end of the defending player's next turn, they get two rad counters whenever they cast a spell
##   BURN_BACK {n, query}    n damage to whoever controlled the last such spell that dealt damage to its controller this turn (RuleWords.burner)
##   WHITEN                  colored mana its controller would add this turn is white, and white mana pays for any color (ManaPool.all_white)
##   DEBT {who, cost, effects, theirs}  `effects` happen at the beginning of its controller's (or that player's) next upkeep unless that
##                           player pays the cost before then: an ability beside their commander, SETTLE, pays it
##   HEIR {spec}             that token, with all triggered abilities of the cards exiled to pay for it
## Statics: `angel_at_zero` (Enduring Angel), `land_toll` (Land Equilibrium).
##   SPOIL {n, safe}         its controller exiles n cards from their graveyard, or loses the game (safe: as many as there are)
##   OUT_WITH                the cards of the event (those just discarded) are exiled from the graveyard with ~ (Toluz)
##   DIVERT                  asks where the cards of GameState.diverted go (AbilityExecutor.settle_diverted)
##   TWO_SEATS               as ~ enters, choose two players (marks.two_seats)
##   OTHER_LOSES {n}         the chosen player the trigger isn't about loses n life
##   SOME_WORDS {n, among}   as ~ enters, choose n of these words (marks.picked_words; condition {"picked": word})
##   HUSH                    this turn and next turn: no attacks, and no targeting players or permanents but by triggered abilities (GameState.hush)
##   WANDER {random, who}    ~ comes back from the graveyard attached to a creature it can enchant, one at random or chosen by the player it's under
##   STRIKE_IN               ~ comes from exile onto the battlefield attacking, beside the creature the trigger is about
##   HOLD_BACK {n}           the spell ~ is goes into exile with n time counters on it, suspended
##   SPOIL_PICK {n}          ... and here says which ones
##   TAKE_NEXT               creatures that would enter under an opponent's control this turn enter under yours (ZoneManager.move, `entered`)
##   CHANNEL                 "Pay 1 life: Add {C}." for this turn
##   PIRACY                  you may tap lands you don't control for mana this turn, to cast spells (RulesEngine.taps_foreign)
##   AT_ODDS {a, b}          until its controller's next turn, the creatures of the players in slots a and b attack the other one if able
##   TRADE_SPELL {spell, target}  the spell in that slot and the creature in the other change controllers; the spell's new one may aim it anew
##   SEE_KINDS {target}      the card types of the spell in that slot are kept for what follows (ctx.paid_types)
##   REBUKE                  what opponents have says "When ~ deals damage to <its controller>, sacrifice ~. You lose 2 life." this turn
## Amounts: PUT_IN {key}, HUES_IT_IS, MODES_CHOSEN. Called by the engine: `entered`, `burnt`, `turn_over`, `quick`, `modes_said`.
## No class_name: preload it (DipperEffects.MerlinEffects).

const Rooms := preload("res://engine/keywords/rooms.gd")
const ExtraEffects := preload("res://engine/abilities/extra_effects.gd")

const HUES := ["W", "U", "B", "R", "G"]
const HUE_NAMES := ["White", "Blue", "Black", "Red", "Green"]
const BASICS := ["Plains", "Island", "Swamp", "Mountain", "Forest"]
const KINDS := ["TWO_HUES", "TWO_LANDS", "LIFE_IN", "EAT_IN", "DRAW_SHORT", "CATCH_UP", "OLD_WOUNDS", "GIVE_UP", "SPOIL", "SPOIL_PICK", "TAKE_NEXT", "CHANNEL", "PIRACY",
	"AT_ODDS", "TRADE_SPELL", "SEE_KINDS", "REBUKE", "STRIKE_IN", "HOLD_BACK",
	"TWO_SEATS", "OTHER_LOSES", "SOME_WORDS", "HUSH", "WANDER", "DIVERT", "OUT_WITH", "NOTE_LIFE", "MARK_ONE", "TWO_NAMES", "EACH_SAYS", "OUT_IN", "TAP_IN", "LIE_LOW", "OUT_MARKED",
	"HURT_BOTH", "WARD_OFF", "SHARED_TYPE", "FREE_KIND", "FALLOUT", "BURN_BACK", "WHITEN", "DEBT", "SETTLE", "HEIR"]


const OspreyEffects := preload("res://engine/abilities/osprey_effects.gd")


static func handles(kind: String) -> bool:
	return kind in KINDS or OspreyEffects.handles(kind)


static func apply(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, fx: AbilityEffect) -> void:
	if OspreyEffects.handles(str(fx.kind)):
		OspreyEffects.apply(ex, engine, entry, source, fx)
		return
	var p := fx.params
	var st := engine.state
	var pid := entry.controller_id
	var key := "%s_%d" % [str(fx.kind).to_lower(), entry.cursor]
	match str(fx.kind):
		"TWO_HUES":
			var hues: Variant = _two_of(ex, engine, entry, pid, key, "color", HUES, HUE_NAMES, _common_hues(engine, pid))
			if hues is Array and source != null:
				source.marks["hues"] = hues
				_tell(engine, pid, "%s: %s and %s." % [ex._name_of(engine, source.object_id), HUE_NAMES[HUES.find(hues[0])], HUE_NAMES[HUES.find(hues[1])]])
		"TWO_LANDS":
			var sorts: Variant = _two_of(ex, engine, entry, pid, key, "basic land type", BASICS, BASICS, _common_lands(engine, pid))
			if sorts is Array and source != null:
				source.marks["land_first"] = sorts[0]
				source.marks["land_second"] = sorts[1]
				_tell(engine, pid, "%s: basic lands of type %s are %s." % [ex._name_of(engine, source.object_id), sorts[0], sorts[1]])
		"LIFE_IN":
			_life_in(ex, engine, entry, source, pid, key, p)
		"EAT_IN":
			var food := _by_worth(engine, _bf(engine).filter(func(o: GameObject) -> bool:
				return o.controller_id == pid and o != source and engine.can_be_sacrificed(o) and Query._matches(o, ex._ref(entry, source), p["query"])), false)
			var eaten: Variant = food if not engine.interactive_seats.has(pid) else _pick_many(ex, engine, entry, pid, key, "Sacrifice which ones? (Stop when you've chosen enough.)", food, food.size())
			if eaten == null or source == null:
				return
			for o in eaten:
				st.zones.sacrifice((o as GameObject).object_id)
			source.marks["eaten_in"] = (eaten as Array).size()
		"DRAW_SHORT":
			_draw_short(ex, engine, entry, key, int(p["n"]), int(p["life"]))
		"CATCH_UP":
			var sizes := {}
			for s in ex._players_for(engine, entry, "EACH_PLAYER"):
				sizes[int(s)] = _in(engine, HAND, int(s)).size()
			var top := 0
			for n in sizes.values():
				top = maxi(top, int(n))
			for seat in sizes:
				for _i in top - int(sizes[seat]):
					engine.draw_card(int(seat))
		"OLD_WOUNDS":
			if source == null:
				return
			var hit: Array = source.marks.get("hurt_ever", [])
			for foe in ex._players_for(engine, entry, "EACH_OPPONENT"):
				if hit.has(TargetingManager.encode_player(int(foe))):
					_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": int(p["n"]), "who": "PID_%d" % int(foe)})
			for walker in _bf(engine).filter(func(o: GameObject) -> bool: return hit.has(o.object_id) and engine.is_planeswalker_now(o)):
				engine.damage_object(source, walker, int(p["n"]))
		"GIVE_UP":
			_give_up(ex, engine, entry, source, pid, key, ex._value(engine, entry, source, p["n"]), bool(p.get("no_yard", false)))
		"NOTE_LIFE":
			if source != null:
				source.marks["life_in"] = int(st.players[pid].life)
				_tell(engine, pid, "%s: %d life noted." % [ex._name_of(engine, source.object_id), int(st.players[pid].life)])
		"MARK_ONE":
			var mine := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return Query._matches(o, ex._ref(entry, source), p["query"])), true)
			var marked: Variant = _pick(ex, engine, entry, pid, key, "Put a %s counter on which one?" % str(p["name"]), mine, false)
			if marked is GameObject:
				engine.add_counters(marked, str(p["name"]), 1, pid)
		"TWO_NAMES":
			if source == null:
				return
			var names: Array = []
			var seats: Array = [pid] + (ex._players_for(engine, entry, "EACH_OPPONENT") as Array).slice(0, 1)
			for seat in seats:
				var word: Variant = AbilityExecutor.NameEffects.ask(ex, engine, entry, int(seat), "%s_%d" % [key, int(seat)], ex._name_of(engine, entry.source_id), {"none": [{"basic_land": true}]})
				if word == null:
					return
				if str(word) != "":
					names.append(str(word))
			source.marks["names"] = names
			_tell(engine, pid, "%s names %s." % [ex._name_of(engine, entry.source_id), " and ".join(PackedStringArray(names))])
		"EACH_SAYS":
			if source == null:
				return
			var said := {}
			for seat in _seats(engine, pid):
				var words_now: Array = p["among"]
				var ans := ex._ask(engine, entry, int(seat), "%s_%d" % [key, int(seat)], "%s: %s?" % [ex._name_of(engine, entry.source_id), " or ".join(PackedStringArray(words_now))],
					words_now.map(func(w: Variant) -> Dictionary: return {"value": str(w), "label": str(w).capitalize(), "detail": ""}))
				if ans.s == "paused":
					return
				said[int(seat)] = str(ans.value) if ans.s == "picked" else str(words_now[0])
			source.marks["said"] = said
			for seat in said:
				_tell(engine, int(seat), "%s: %s." % [ex._name_of(engine, entry.source_id), str(said[seat])])
		"OUT_IN":
			if source == null:
				return
			var dead := _by_worth(engine, _in(engine, GY, pid).filter(func(o: GameObject) -> bool: return o != source and Query._matches(o, source, p["query"])), true)
			var taken: Variant = dead if not engine.interactive_seats.has(pid) else _pick_many(ex, engine, entry, pid, key, "Exile which cards? (Stop when you've chosen enough.)", dead, dead.size())
			if taken == null:
				return
			st.move_group += 1
			for o in taken:
				var away: GameObject = st.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)
				if away != null and source.zone == EngineEnums.ZoneId.STACK:
					source.marks["cost_exiled"] = (source.marks.get("cost_exiled", []) as Array) + [away.object_id]
				elif away != null:
					away.marks["exiled_with"] = source.object_id
		"TAP_IN":
			if source == null:
				return
			var slow := ex._ask_yes_no(engine, entry, pid, key, "Have %s enter tapped and get %d rad counters?" % [ex._name_of(engine, source.object_id), int(p["rad"])])
			if slow.s == "picked" and bool(slow.value):
				source.tapped = true
				_do(ex, engine, entry, source, "RAD", {"n": int(p["rad"]), "who": "CONTROLLER"})
		"LIE_LOW":
			var fell: GameObject = st.objects.get(int(entry.ctx.get("new_id", 0)))
			if fell != null and fell.zone == GY and not fell.is_token:
				var rests: GameObject = st.zones.move(fell.object_id, EX, fell.owner_id)
				if rests != null:
					rests.counters["time"] = int(rests.counters.get("time", 0)) + ex._value(engine, entry, source, p["n"])
					rests.cast_mode = "suspend"
		"OUT_MARKED":
			var goes := _target(engine, entry, p)
			var gone_out: GameObject = st.zones.move(goes.object_id, EX, goes.owner_id) if goes != null and goes.zone == BF else null
			if gone_out != null:
				engine.add_counters(gone_out, str(p["name"]), 1, pid)
				ex._remember_exiled(engine, entry, gone_out)
		"HURT_BOTH":
			_hurt_both(ex, engine, entry, source, pid, key, p)
		"WARD_OFF":
			var knows := source if source != null else engine.as_it_left(entry.source_id).get("old") as GameObject
			if knows == null or knows.chosen_player < 0:
				return
			_do(ex, engine, entry, source, "PLAYER_GAINS", {"what": ["protection from player %d" % knows.chosen_player], "who": "CONTROLLER", "until": "TURN"})
			_do(ex, engine, entry, source, "PUMP", {"target": p["target"], "keywords": ["Protection from player %d" % knows.chosen_player], "power": 0, "toughness": 0, "duration": "END_OF_TURN"})
		"SHARED_TYPE":
			_shared_type(ex, engine, entry, source, pid, key)
		"FALLOUT":
			for foe in ex._players_for(engine, entry, "DEFENDER"):
				var cloud := PreconEffects._ability_object(engine, pid, "Whenever the chosen player casts a spell, that player gets two rad counters.", "", source)
				cloud.chosen_player = int(foe)
				cloud.marks["watch_of"] = entry.source_id
				st.watches.append({"object_id": cloud.object_id, "eot": false, "until_turn_of": -1, "after": [int(foe), int(st.players[int(foe)].turns_taken)]})
		"BURN_BACK":
			var burner := RulesEngine.RuleWords.burner(st, pid, p["query"])
			if burner >= 0:
				ex._damage_player(engine, entry, burner, ex._value(engine, entry, source, p["n"]))
		"WHITEN":
			if engine.mana.pool(pid) != null:
				engine.mana.pool(pid).all_white = true
				_tell(engine, pid, "%s: colored mana is white this turn, and white mana pays for any color." % ex._name_of(engine, entry.source_id))
		"DEBT":
			for debtor in ex._players_for(engine, entry, str(p["who"])):
				var called := ex._name_of(engine, entry.source_id)
				var owes := PreconEffects._ability_object(engine, int(debtor), "%s: Settle this debt." % str(p["cost"]), called, source)
				owes.marks["debt"] = str(p["cost"])
				for ab in (owes.definition as CardDefinition).abilities:
					if not (ab as Ability).restrictions.has("NO_STACK"):
						(ab as Ability).restrictions.append("NO_STACK")
				st.emblems.append({"player_id": int(debtor), "text": "%s: owed for %s before the next upkeep it names." % [str(p["cost"]), called], "object_id": owes.object_id})
				st.delayed.append({"step": "UPKEEP", "whose": "PLAYER", "whose_id": int(debtor) if bool(p.get("theirs", false)) else pid, "turn": st.turn_number, "step_index": int(st.step),
					"controller": pid, "object_id": entry.source_id, "effects": _as_effects(p["effects"]), "ctx": entry.ctx.duplicate(), "targets": entry.targets.duplicate(),
					"choices": {}, "debt": owes.object_id})
				settle_own(engine, owes.object_id)
		"SETTLE":
			if source != null and source.marks.has("debt"):
				drop_debt(engine, source.object_id)
				_tell(engine, pid, "%s is paid off." % (source.definition as CardDefinition).name)
		"HEIR":
			var spec: Dictionary = (p["spec"] as Dictionary).duplicate(true)
			var gone: Array = AbilityExecutor.PlayEffects._cards(ex, engine, entry, "PAID")
			var was_me: GameObject = engine.as_it_left(entry.source_id).get("old")
			var rules: Array = []
			for card in ([was_me] if was_me != null else []) + gone:
				for said in OracleIr.normalize((card as GameObject).definition as CardDefinition).split("\n"):
					if ["When ", "Whenever ", "At the beginning of "].any(func(w: String) -> bool: return str(said).begins_with(w)) and not rules.has(str(said)):
						rules.append(str(said))
			spec["rules"] = rules
			_do(ex, engine, entry, source, "CREATE_TOKEN", {"count": 1, "spec": spec})
		"FREE_KIND":
			var sort := source if source != null else engine.as_it_left(entry.source_id).get("old") as GameObject
			if sort != null and sort.chosen_type != "":
				_do(ex, engine, entry, source, "ZONE_PLAY", {"who": "CONTROLLER", "spec": {"zone": "CAST", "spells": [{"type": sort.chosen_type.to_lower()}], "free": true, "once": true, "next": true}})
		"SPOIL":
			var due := ex._value(engine, entry, source, p["n"])
			_spoil(engine, entry, source, pid, ex, mini(due, _in(engine, GY, pid).size()) if bool(p.get("safe", false)) else due, bool(p.get("safe", false)))
		"DIVERT":
			ex.settle_diverted(engine, entry)
		"OUT_WITH":
			for id in entry.ctx.get("object_ids", []):
				var card: GameObject = engine.state.objects.get(int(id))
				if card != null and card.zone == GY:
					ex._remember_exiled(engine, entry, engine.state.zones.move(card.object_id, EX, card.owner_id))
		"TWO_SEATS":
			if source == null:
				return
			var ids := range(st.players.size()).filter(func(i: int) -> bool: return not st.players[i].lost)
			var pair: Variant = ids
			if ids.size() > 2:
				pair = _two_of(ex, engine, entry, pid, key, "player", ids, ids.map(func(i: int) -> String: return st.players[i].name), ids.filter(func(i: int) -> bool: return i != pid) + [pid])
				if pair == null:
					return
			source.marks["two_seats"] = pair
		"OTHER_LOSES":
			var me := source if source != null else engine.as_it_left(entry.source_id).get("old") as GameObject
			for seat in (me.marks.get("two_seats", []) if me != null else []):
				if int(seat) != int(entry.ctx.get("player_id", -1)):
					_do(ex, engine, entry, source, "LOSE_LIFE", {"n": p["n"], "who": "PID_%d" % int(seat)})
		"SOME_WORDS":
			if source == null:
				return
			var words: Array = p["among"]
			var chosen: Variant = _two_of(ex, engine, entry, pid, key, "ability", words, words, words) if int(p["n"]) == 2 else words.slice(0, int(p["n"]))
			if chosen != null:
				source.marks["picked_words"] = chosen
		"HUSH":
			st.hush = st.turn_number
		"WANDER":
			_wander(ex, engine, entry, pid, p)
		"STRIKE_IN":
			if source == null or source.zone != EX or st.objects.get(source.object_id) != source:
				return
			var lead: GameObject = st.objects.get(int(entry.ctx.get("object_id", 0)))
			var back: GameObject = st.zones.move(source.object_id, BF, source.owner_id)
			if back != null:
				AbilityExecutor.PileEffects.join_attack(engine, lead, back)
		"HOLD_BACK":
			var gone: GameObject = null
			for e in (st.stack as MagicStack).entries.duplicate():
				if (e as StackEntry).kind == StackEntry.Kind.SPELL and (e as StackEntry).object_id == entry.source_id:
					(st.stack as MagicStack).remove_by_stack_id((e as StackEntry).stack_id)
					gone = st.zones.move(entry.source_id, EX, (st.objects[entry.source_id] as GameObject).owner_id)
			if gone != null:
				gone.counters["time"] = int(gone.counters.get("time", 0)) + ex._value(engine, entry, source, p["n"])
				gone.cast_mode = "suspend"
		"SPOIL_PICK":
			var yard := _in(engine, GY, pid)
			var lost: Variant = _pick_many(ex, engine, entry, pid, key, "Exile which card from your graveyard?", yard, mini(int(p["n"]), yard.size()), true)
			if lost != null:
				for card in lost:
					st.zones.move((card as GameObject).object_id, EX, (card as GameObject).owner_id)
		"TAKE_NEXT":
			st.takers.append({"pid": pid, "turn": st.turn_number})
		"PIRACY":
			st.pirates.append({"pid": pid, "turn": st.turn_number})
		"AT_ODDS":
			var one := TargetingManager.decode_player(int(entry.targets[int(p["a"])]))
			var two := TargetingManager.decode_player(int(entry.targets[int(p["b"])]))
			if one < 0 or two < 0 or one == two:
				return
			var till := {"pid": pid, "turns": int(st.players[pid].turns_taken)}
			for side in [[one, two], [two, one]]:
				st.orders.append({"who": side[0], "turns": 0, "till": till, "rule": {"must": "attack", "at": side[1]}})
		"TRADE_SPELL":
			_trade_spell(ex, engine, entry, source, p)
		"SEE_KINDS":
			var seen := AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(p["target"])]))
			var shown: GameObject = st.objects.get(seen.object_id) if seen != null else null
			entry.ctx["paid_types"] = [(shown.definition as CardDefinition).type_line] if shown != null and shown.definition is CardDefinition else []
		"REBUKE":
			_do(ex, engine, entry, source, "PUMP", {"each": {"controller": "OPPONENT", "permanent": true}, "duration": "END_OF_TURN", "keywords": [], "power": 0, "toughness": 0,
				"fixed": true, "grant_text": "When ~ deals damage to player %d, sacrifice ~. You lose 2 life." % pid})
		"CHANNEL":
			var o := PreconEffects._ability_object(engine, pid, "Pay 1 life: Add {C}.", "Until end of turn", source)
			st.emblems.append({"player_id": pid, "text": "Until end of turn: Pay 1 life: Add {C}.", "object_id": o.object_id, "turn": st.turn_number})


# --- Texts that change by themselves ------------------------------------------------------------------------------------------------------

## The color word every other one has become ("" = none): the newest Swirl the Mists (static `hue_words`).
static func hue_word(engine: RulesEngine) -> String:
	var out := ""
	var newest := -1
	for pair in RulesEngine.RuleWords.standing(engine.state, "hue_words"):
		var it: GameObject = pair[0]
		if HUES.has(it.chosen_color) and it.timestamp > newest:
			newest = it.timestamp
			out = str(HUE_NAMES[HUES.find(it.chosen_color)]).to_lower()
	return out


## A card with the color words in its text changed to the one that rules them now; the card itself when there's nothing to change.
static func swirled(engine: RulesEngine, own: CardDefinition, to: String = "?") -> CardDefinition:
	var word := hue_word(engine) if to == "?" else to
	if word == "" or own == null:
		return own
	var said := own
	for w in ExtraEffects.words_in(own, ["color"]):
		if str(w) != word:
			said = ExtraEffects.reworded(engine, said, str(w), word)
	return said


## Keeps the texts of permanents and spells what they should be (Holding.settle): color words (Swirl the Mists), and "As long as the top card of
## your graveyard is a creature card, ~ has the full text of that card and has the text ..." (static `top_shape`, Volrath's Shapeshifter).
static func shapes(engine: RulesEngine) -> void:
	var st := engine.state
	for pair in RulesEngine.RuleWords.standing(st, "top_shape"):
		var it: GameObject = pair[0]
		if not it.marks.has("shifter"):
			it.marks["shifter"] = {"own": it.definition, "said": it.definition, "top": 0, "adds": str((pair[1] as Dictionary)["top_shape"])}
			st.shifters.append(it.object_id)
	for id in st.shifters.duplicate():
		var o: GameObject = st.objects.get(int(id))
		if o == null or o.zone != BF or o.face_down or o.definition != (o.marks["shifter"] as Dictionary)["said"]:
			st.shifters.erase(id)
			if o != null and o.zone == BF:
				o.marks.erase("shifter")
			continue
		var how: Dictionary = o.marks["shifter"]
		var yard := _in(engine, GY, o.controller_id)
		var top: GameObject = yard[0] if not yard.is_empty() and ((yard[0] as GameObject).definition as CardDefinition).is_creature() else null
		if int(how["top"]) == (top.object_id if top != null else 0):
			continue
		how["top"] = top.object_id if top != null else 0
		if top == null:
			_retext(o, how["own"], how["own"])
		else:
			var copy: CardDefinition = Rooms.copiable(top.definition).copy_def()
			ZoneManager.apply_copy_exceptions(copy, {"rules": [str(how["adds"])]})
			_retext(o, how["own"], copy)
		how["said"] = o.definition
	var word := hue_word(engine)
	if word == "" and st.swirled.is_empty():
		return
	var about: Array = _bf(engine)
	var spells := {}
	for e in ((st.stack as MagicStack).entries if st.stack is MagicStack else []):
		var card: GameObject = st.objects.get((e as StackEntry).object_id)
		if (e as StackEntry).kind == StackEntry.Kind.SPELL and card != null and card.definition is CardDefinition and not card.face_down:
			spells[card.object_id] = e
			about.append(card)
	for o in about:
		var it := o as GameObject
		var had: Dictionary = it.marks.get("swirl", {})
		if not had.is_empty() and str(had["to"]) == word and it.definition == had["said"]:
			continue
		if not had.is_empty() and it.definition == had["said"] and had["own"] != had["said"]:
			if spells.has(it.object_id):
				ExtraEffects._reread(spells[it.object_id], it.definition, had["own"])
			_retext(it, had["own"], had["own"])
		it.marks.erase("swirl")
		st.swirled.erase(it.object_id)
		if word == "" or it.face_down or not (it.definition is CardDefinition):
			continue
		var own := it.definition as CardDefinition
		var said := swirled(engine, own, word)
		it.marks["swirl"] = {"to": word, "own": own, "said": said}
		st.swirled[it.object_id] = true
		if said != own:
			if spells.has(it.object_id):
				ExtraEffects._reread(spells[it.object_id], own, said)
			_retext(it, own, said)
	for gone in st.swirled.keys():
		if not st.objects.has(int(gone)):
			st.swirled.erase(gone)


## `o` says `said` now; `own` is what it says by itself.
static func _retext(o: GameObject, own: CardDefinition, said: CardDefinition) -> void:
	if said == own:
		if o.printed_def == own:
			o.printed_def = null
	elif o.printed_def == null:
		o.printed_def = own
	o.definition = said
	Rooms.settle(o)


## An Aura that goes looking for another creature (Infectious Rage, Traveling Plague): it's a new object in the graveyard by now.
static func _wander(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, _pid: int, p: Dictionary) -> void:
	var st := engine.state
	var seats: Array = ex._players_for(engine, entry, str(p.get("who", "CONTROLLER")))
	var aura: GameObject = null
	for seat in st.players.size():
		for o in _in(engine, GY, seat):
			if (o as GameObject).object_id == entry.source_id or (o as GameObject).linked_from == entry.source_id:
				aura = o
	if aura == null or seats.is_empty():
		return
	var boss := int(seats[0])
	var hosts := _bf(engine).filter(func(o: GameObject) -> bool: return engine.is_creature_now(o) and AbilityExecutor.AttachEffects.may_be_on(engine, aura, o.object_id, boss))
	if hosts.is_empty():
		return
	var host: GameObject = null
	if bool(p.get("random", false)):
		host = hosts[st.rng.randi_range(0, hosts.size() - 1)]
	else:
		var theirs := hosts.filter(func(o: GameObject) -> bool: return o.controller_id != boss)
		var got: Variant = _pick(ex, engine, entry, boss, "wander_%d" % entry.cursor, "%s comes back under your control: attached to which creature?" % ex._name_of(engine, aura.object_id), hosts, false,
			_best(engine, theirs if not theirs.is_empty() else hosts, true))
		if not (got is GameObject):
			return
		host = got
	st.entering_host = host.object_id
	st.zones.move(aura.object_id, BF, boss)
	st.entering_host = 0


## A spell for a creature (CR 701.12b: nothing happens when the same player has both, or one of them is gone).
static func _trade_spell(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, p: Dictionary) -> void:
	var spell := AbilityExecutor.StackEffects.on_stack(engine, int(entry.targets[int(p["spell"])]))
	var key := "traded_%d" % entry.cursor
	if not entry.ctx.has(key):
		entry.ctx[key] = -1
		var beast := _target(engine, entry, p)
		if spell == null or beast == null or beast.zone != BF or beast.controller_id == spell.controller_id:
			return
		var them := spell.controller_id
		var new_boss := beast.controller_id
		spell.controller_id = new_boss
		var card: GameObject = engine.state.objects.get(spell.object_id)
		if card != null:
			card.controller_id = new_boss
		_do(ex, engine, entry, beast, "GIVE_CONTROL", {"who": "PID_%d" % them, "duration": ""})
		entry.ctx[key] = new_boss
	if spell != null:
		AbilityExecutor.StackEffects.retarget(ex, engine, entry, source, {"of": {"target": int(p["spell"])}, "by_seat": spell.controller_id})


# --- As it enters ---------------------------------------------------------------------------------------------------------------------------

## Two different ones of `list`; null while it's asked.
static func _two_of(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, key: String, what: String, list: Array, names: Array, auto: Array) -> Variant:
	var out: Array = []
	for i in 2:
		var open := list.filter(func(w: Variant) -> bool: return not out.has(w))
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, i], "Choose %s %s" % ["the first" if i == 0 else "the second", what],
			open.map(func(w: Variant) -> Dictionary: return {"value": list.find(w), "label": str(names[list.find(w)]), "detail": ""}))
		if ans.s == "paused":
			return null
		out.append(list[int(ans.value)] if ans.s == "picked" else auto.filter(func(w: Variant) -> bool: return not out.has(w))[0])
	return out


## The colors by how many of a player's cards have them, the most common first.
static func _common_hues(engine: RulesEngine, pid: int) -> Array:
	var n := {}
	for zone in [HAND, LIB, BF, GY]:
		for o in (_of(engine, pid) if zone == BF else _in(engine, zone, pid)):
			for c in ((o as GameObject).definition as CardDefinition).colors if (o as GameObject).definition is CardDefinition else []:
				n[str(c)] = int(n.get(str(c), 0)) + 1
	var out := HUES.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool: return int(n.get(a, 0)) > int(n.get(b, 0)) or (int(n.get(a, 0)) == int(n.get(b, 0)) and HUES.find(a) < HUES.find(b)))
	return out


## The rivals' basic land types, the most common first: that's the one to turn into another.
static func _common_lands(engine: RulesEngine, pid: int) -> Array:
	var n := {}
	for o in _bf(engine):
		if (o as GameObject).controller_id != pid:
			for sort in BASICS:
				if Query._matches(o, o, {"basic_land": true, "subtype": sort}):
					n[sort] = int(n.get(sort, 0)) + 1
	var out := BASICS.duplicate()
	out.sort_custom(func(a: String, b: String) -> bool: return int(n.get(a, 0)) > int(n.get(b, 0)) or (int(n.get(a, 0)) == int(n.get(b, 0)) and BASICS.find(a) < BASICS.find(b)))
	return out


static func _life_in(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String, p: Dictionary) -> void:
	var life: int = engine.state.players[pid].life
	var most := maxi(0, life) if engine.state.players[pid].can_pay(1) and not engine.cant_pay_with("life") else 0
	if p.has("most"):
		most = mini(most, maxi(0, ex._value(engine, entry, source, p["most"])))
	var n := 0
	if most > 0:
		var ans := ex._ask(engine, entry, pid, key, "Pay how much life?", range(most + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""}))
		if ans.s == "paused":
			return
		n = int(ans.value) if ans.s == "picked" else mini(most, clampi(int((life - 10) / 3.0), 1, 8))
	if n > 0:
		engine.pay_life(pid, n)
	if source != null:
		source.marks["life_in"] = n
	_tell(engine, pid, "%s pays %d life." % [engine.state.players[pid].name, n])


# --- Spells and abilities -------------------------------------------------------------------------------------------------------------------

static func _draw_short(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, key: String, most: int, life: int) -> void:
	var plan: Array = []
	for raw in ex._players_for(engine, entry, "EACH_PLAYER"):
		var pid := int(raw)
		var ans := ex._ask(engine, entry, pid, "%s_%d" % [key, pid], "Draw how many cards? (%d life for each one fewer than %d)" % [life, most],
			range(most, -1, -1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""}))
		if ans.s == "paused":
			return
		plan.append([pid, int(ans.value) if ans.s == "picked" else mini(most, maxi(0, _in(engine, LIB, pid).size() - 1))])
	var short := {}
	for row in plan:
		var who: PlayerState = engine.state.players[int(row[0])]
		var before := int(who.draws_this_turn)
		for _i in int(row[1]):
			engine.draw_card(int(row[0]))
		short[int(row[0])] = maxi(0, most - (int(who.draws_this_turn) - before))
	for seat in short:
		if int(short[seat]) > 0:
			engine.gain_life(int(seat), int(short[seat]) * life)


## Lich's Mastery: what's least missed goes first, and ~ itself last.
static func _give_up(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String, n: int, no_yard: bool = false) -> void:
	var yard: Array = [] if no_yard else _by_worth(engine, _in(engine, GY, pid), false)
	var held := _by_worth(engine, _in(engine, HAND, pid), false)
	var mine := _by_worth(engine, _of(engine, pid).filter(func(o: GameObject) -> bool: return o != source), false)
	var all := yard + held + mine
	if source != null and source.zone == BF and source.controller_id == pid:
		all.append(source)
	var out: Variant = all if n >= all.size() else _pick_many(ex, engine, entry, pid, key, "Exile what? (%d in all)" % n, all, n, true)
	if out == null:
		return
	engine.state.move_group += 1
	for o in out:
		engine.state.zones.move((o as GameObject).object_id, EX, (o as GameObject).owner_id)


## Nefarious Lich: the damage may be dealt several times at once, so what earlier ones still take from the graveyard counts as gone.
static func _spoil(engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, ex: AbilityExecutor, wanted: int, safe: bool = false) -> void:
	var n := wanted
	var due := 0
	for e in (engine.state.stack as MagicStack).entries:
		for fx in (e as StackEntry).effects:
			if (e as StackEntry).controller_id == pid and (fx as AbilityEffect).kind == &"SPOIL_PICK":
				due += int((fx as AbilityEffect).params["n"])
	var yard := _by_worth(engine, _in(engine, GY, pid), false)
	if safe:
		n = mini(n, maxi(0, yard.size() - due))
	if yard.size() - due < n:
		_do(ex, engine, entry, source, "LOSE_GAME", {"who": "CONTROLLER"})
		return
	if engine.interactive_seats.has(pid) and yard.size() - due > n:
		var pick := AbilityEffect.new()
		pick.kind = &"SPOIL_PICK"
		pick.params = {"n": n}
		engine.put_synthetic(source, pid, [pick], {}, entry.source_id)
		return
	for card in yard.slice(0, n):
		engine.state.zones.move((card as GameObject).object_id, EX, (card as GameObject).owner_id)


# --- What the engine asks ---------------------------------------------------------------------------------------------------------------------

## Something came onto the battlefield. A token goes over to whoever takes this turn's creatures (cards already did, ZoneManager.move);
## "If a creature you control would enter while you control an attacking creature, instead it enters tapped and attacking."
static func entered(engine: RulesEngine, o: GameObject) -> void:
	if o.is_token and not engine.state.takers.is_empty():
		o.controller_id = taker_of(engine.state, o.controller_id, engine.is_creature_now(o))
	if engine._is_land(o):
		_land_toll(engine, o)
	var cs := engine.state.combat as CombatState
	if cs == null or cs.attacker_ids.is_empty() or cs.attacker_ids.has(o.object_id) or not engine.is_creature_now(o):
		return
	var lead: GameObject = null
	for id in cs.attacker_ids:
		var fighter: GameObject = engine.state.objects.get(id)
		if fighter != null and fighter.zone == BF and fighter.controller_id == o.controller_id:
			lead = fighter
			break
	if lead != null and RulesEngine.RuleWords.standing(engine.state, "joins_attack").any(func(pair: Array) -> bool: return pair[0] != o and (pair[0] as GameObject).controller_id == o.controller_id):
		o.tapped = true
		cs.join(o.object_id, lead.object_id)


## Who really gets a creature that would enter under `pid`'s control (Gather Specimens).
static func taker_of(st: GameState, pid: int, creature: bool) -> int:
	if creature:
		for row in st.takers:
			if int(row["turn"]) == st.turn_number and not st.players[int(row["pid"])].lost:
				pid = int(row["pid"])
	return pid


## "A player losing unspent mana causes that player to lose that much life." `gone`: player -> how much was just lost.
static func burnt(engine: RulesEngine, gone: Dictionary) -> void:
	if gone.is_empty() or RulesEngine.RuleWords.standing(engine.state, "mana_burn").is_empty():
		return
	var src: GameObject = RulesEngine.RuleWords.standing(engine.state, "mana_burn")[0][0]
	for pid in gone:
		if int(gone[pid]) > 0 and not engine.state.players[int(pid)].lost:
			var entry := StackEntry.new()
			entry.stack_id = -1
			entry.kind = StackEntry.Kind.TRIGGERED
			entry.source_id = src.object_id
			entry.controller_id = src.controller_id
			_do(engine.executor, engine, entry, src, "LOSE_LIFE", {"n": int(gone[pid]), "who": "PID_%d" % int(pid)})


## Land Equilibrium: "If an opponent who controls at least as many lands as you do would put a land onto the battlefield, that player
## instead puts that land onto the battlefield then sacrifices a land of their choice." (at once: nobody can respond)
static func _land_toll(engine: RulesEngine, o: GameObject) -> void:
	for pair in RulesEngine.RuleWords.standing(engine.state, "land_toll"):
		var src: GameObject = pair[0]
		var pid := o.controller_id
		if src.controller_id == pid:
			continue
		var theirs := _of(engine, pid).filter(func(x: GameObject) -> bool: return x != o and engine._is_land(x)).size()
		if theirs < _of(engine, src.controller_id).filter(func(x: GameObject) -> bool: return engine._is_land(x)).size():
			continue
		var fx := _as_effects([{"kind": "SACRIFICE", "params": {"n": 1, "type": "land", "who": "CONTROLLER"}}])
		if engine.interactive_seats.has(pid):
			engine.put_synthetic(src, pid, fx, {"at_once": true, "back_to": engine.state.awaiting.get("player_id", engine.state.active_player_id)})
			continue
		var entry := StackEntry.new()
		entry.stack_id = -1
		entry.kind = StackEntry.Kind.TRIGGERED
		entry.source_id = src.object_id
		entry.controller_id = pid
		for one in fx:
			engine.executor._apply(engine, entry, src, one)


## Enduring Angel: "If your life total would be reduced to 0 or less, instead transform ~ and your life total becomes 3. Then if ~ didn't
## transform this way, you lose the game." What the life total is then.
static func caught(engine: RulesEngine, pid: int, v: int) -> int:
	for pair in RulesEngine.RuleWords.standing(engine.state, "angel_at_zero"):
		var src: GameObject = pair[0]
		if src.controller_id != pid:
			continue
		var was: Variant = src.definition
		KeywordActions.transform(engine, src)
		_tell(engine, pid, "%s: life total becomes 3." % engine.executor._name_of(engine, src.object_id))
		if src.definition == was:
			engine.sba.lose(engine.state, engine.state.players[pid])
		return int(pair[1]["angel_at_zero"])
	return v


## [{kind, params}, ...] as effects something on the stack can carry out.
static func _as_effects(list: Array) -> Array:
	return list.map(func(row: Dictionary) -> AbilityEffect:
		var one := AbilityEffect.new()
		one.kind = StringName(str(row["kind"]))
		one.params = (row["params"] as Dictionary).duplicate(true)
		return one)


## What a debt (DEBT) hangs on goes away; false when it's gone already, because it was paid.
static func drop_debt(engine: RulesEngine, oid: int) -> bool:
	var st := engine.state
	if not st.zones.get_zone(BF).emblem_ids.has(oid):
		return false
	st.zones.get_zone(BF).emblem_ids.erase(oid)
	st.emblems = st.emblems.filter(func(row: Variant) -> bool: return int((row as Dictionary).get("object_id", 0)) != oid)
	engine.layers.forget_grants()
	return true


## A seat nobody plays pays what it owes as soon as it can.
static func settle_own(engine: RulesEngine, oid: int) -> void:
	var o: GameObject = engine.state.objects.get(oid)
	if o == null or engine.interactive_seats.has(o.controller_id) or not engine.state.zones.get_zone(BF).emblem_ids.has(oid):
		return
	var cost := ManaCost.parse(str(o.marks["debt"]))
	if engine.can_afford(o.controller_id, cost):
		engine.pay_now(o.controller_id, cost)
		drop_debt(engine, oid)
		_tell(engine, o.controller_id, "%s is paid off." % (o.definition as CardDefinition).name)


## The turn is over: what only lasted for it is gone.
static func turn_over(st: GameState) -> void:
	st.takers = []
	st.pirates = []
	for p in st.players:
		if (p as PlayerState).mana is ManaPool:
			((p as PlayerState).mana as ManaPool).all_white = false
	st.began_untapped = (st.zones.get_zone(BF).object_ids as Array).filter(func(id: Variant) -> bool: return st.objects.get(int(id)) != null and not (st.objects[int(id)] as GameObject).tapped)
	for row in st.emblems.duplicate():
		if (row as Dictionary).has("turn"):
			st.emblems.erase(row)
			st.zones.get_zone(BF).emblem_ids.erase(int(row["object_id"]))
			st.objects.erase(int(row["object_id"]))


## "All creatures can attack your opponents and planeswalkers your opponents control as though those creatures had haste." `pid` -1: is there anyone?
static func quick(engine: RulesEngine, o: GameObject, pid: int = -1, what: GameObject = null) -> bool:
	if what != null and not engine.is_planeswalker_now(what):
		return false
	return RulesEngine.RuleWords.standing(engine.state, "quick_at").any(func(pair: Array) -> bool:
		var by := (pair[0] as GameObject).controller_id
		if pid >= 0:
			return pid != by
		return engine.state.players.any(func(p: PlayerState) -> bool: return not p.lost and p.player_id != by and p.player_id != o.controller_id))


## How often a mode is chosen for the spell a trigger is about (Riku of Many Paths). Modes are picked as a spell resolves here, so a
## player who may choose more or fewer of them says how many now, and that many it will be. Null while it's asked.
static func modes_said(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry) -> Variant:
	var on: StackEntry = null
	for e in (engine.state.stack as MagicStack).entries:
		if (e as StackEntry).kind == StackEntry.Kind.SPELL and (e as StackEntry).object_id == int(entry.ctx.get("object_id", 0)):
			on = e
	if on == null:
		return 1
	if on.ctx.has("modes_fixed"):
		return (on.ctx["modes_fixed"] as Array).size()
	var said: AbilityEffect = null
	for fx in on.effects:
		if (fx as AbilityEffect).kind == &"MODAL":
			said = fx
			break
	if said == null:
		return 1
	var all := (said.params["modes"] as Array).size()
	if on.ctx.has("modes_n"):
		return clampi(int(on.ctx["modes_n"]), 1, all)
	var spell: GameObject = engine.state.objects.get(on.object_id)
	var least := maxi(0, ex._value(engine, on, spell, said.params.get("choose", 1)))
	var most := maxi(least, ex._value(engine, on, spell, said.params.get("any_up_to", 0)))
	var more: Dictionary = said.params.get("more_if", {}) if said.params.get("more_if") is Dictionary else {}
	if not more.is_empty() and (bool(on.ctx["more_modes"]) if bool(more.get("cast", false)) and on.ctx.has("more_modes") else ex._cond_holds(engine, on, spell, more["cond"])):
		least = int(more.get("min", 1))
		most = maxi(least, int(more["n"]))
	if not bool(said.params.get("repeat", false)):
		most = mini(most, all)
	least = clampi(least, 1, maxi(1, most))
	if most <= least:
		return least
	var ans := ex._ask(engine, entry, on.controller_id, "modes_said", "How many modes will you choose for %s?" % ex._name_of(engine, on.object_id),
		range(least, most + 1).map(func(i: int) -> Dictionary: return {"value": i, "label": str(i), "detail": ""}))
	if ans.s == "paused":
		return null
	var n := int(ans.value) if ans.s == "picked" else most
	on.ctx["modes_n"] = n
	return n


## Volcano Hellion: how much is said as the ability resolves. The bot kills the creature if that leaves it enough life.
static func _hurt_both(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String, p: Dictionary) -> void:
	var victim := _target(engine, entry, p)
	var ans := ex._ask(engine, entry, pid, key, "How much damage to you and %s?" % (ex._name_of(engine, victim.object_id) if victim != null else "nothing else"), _numbers(0, 99))
	if ans.s == "paused":
		return
	var n := 0
	if ans.s == "picked":
		n = int(ans.value)
	elif victim != null and victim.controller_id != pid:
		var need := engine.toughness_of(victim) - victim.damage_marked
		n = need if int(engine.state.players[pid].life) > need + 5 else 0
	if n <= 0:
		return
	var was := engine.sure_damage
	engine.sure_damage = true
	_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": n, "who": "CONTROLLER"})
	if victim != null:
		_do(ex, engine, entry, source, "DEAL_DAMAGE", {"n": n, "target": p["target"]})
	engine.sure_damage = was


## Apex Observatory: "choose a card type shared among two exiled cards used to craft it".
static func _shared_type(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, pid: int, key: String) -> void:
	if source == null:
		return
	var seen := {}
	for o in engine.state.objects.values():
		var card := o as GameObject
		if card == null or card.zone != EX or int(card.marks.get("exiled_with", 0)) != source.object_id or not card.definition is CardDefinition:
			continue
		for kind in ["Creature", "Artifact", "Enchantment", "Instant", "Sorcery", "Planeswalker", "Land", "Battle", "Kindred"]:
			if (card.definition as CardDefinition).type_line.contains(kind):
				seen[kind] = int(seen.get(kind, 0)) + 1
	var both := seen.keys().filter(func(k: Variant) -> bool: return int(seen[k]) >= 2)
	if both.is_empty():
		return
	var ans := ex._ask(engine, entry, pid, key, "Choose a card type for %s." % ex._name_of(engine, source.object_id), both.map(func(k: Variant) -> Dictionary: return {"value": str(k), "label": str(k), "detail": ""}))
	if ans.s == "paused":
		return
	source.chosen_type = str(ans.value) if ans.s == "picked" else str(both[0])
	_tell(engine, pid, "%s: %s." % [ex._name_of(engine, source.object_id), source.chosen_type])


## Herald of Leshrac's cumulative upkeep: null while something is asked, else whether `n` such permanents other players control were taken.
static func grab(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, pid: int, query: Dictionary, n: int, called: String) -> Variant:
	var there := _by_worth(engine, _bf(engine).filter(func(o: GameObject) -> bool: return o.controller_id != pid and Query._matches(o, o, query)), true)
	if there.size() < n:
		return false
	var ans := ex._ask_yes_no(engine, entry, pid, "grab", "Cumulative upkeep for %s: gain control of %d of them? (No sacrifices it.)" % [called, n])
	if ans.s == "paused":
		return null
	if ans.s == "picked" and not bool(ans.value):
		return false
	var got: Variant = _pick_many(ex, engine, entry, pid, "grab_which", "Gain control of which one?", there, n, true)
	if got == null:
		return null
	for o in got:
		AbilityExecutor.Holding.give(engine, entry, o, pid, "")
	return true


## What a trigger asks about its event (`only_when`), at the end of the chain of helpers.
static func lets(engine: RulesEngine, source: GameObject, how: Dictionary, ctx: Dictionary) -> bool:
	## "Whenever a creature blocks a creature with lesser power"
	if how.has("beats"):
		var strong: GameObject = engine.state.objects.get(int(ctx.get("attacker_id" if str(how["beats"]) == "ATTACKER" else "blocker_id", 0)))
		var weak: GameObject = engine.state.objects.get(int(ctx.get("blocker_id" if str(how["beats"]) == "ATTACKER" else "attacker_id", 0)))
		if strong == null or weak == null or engine.power_of(strong) <= engine.power_of(weak):
			return false
	## "an opponent who controls an artifact named ~ ... during their turn"
	if how.has("ringed"):
		var seat := int(ctx.get("player_id", -1))
		if source == null or seat != engine.state.active_player_id:
			return false
		return _of(engine, seat).any(func(o: GameObject) -> bool: return not o.face_down and Query._matches(o, source, {"type": "artifact", "name": str(how["ringed"])}))
	return true


static func value(ex: AbilityExecutor, engine: RulesEngine, entry: StackEntry, source: GameObject, d: Dictionary) -> Variant:
	match str(d.get("expr", "")):
		## ("the life paid as it entered")
		"PUT_IN":
			return int(source.marks.get(str(d["key"]), 0)) if source != null else 0
		"HUES_IT_IS":
			return hues_shared(engine.state.objects.get(int(entry.ctx.get("object_id", 0))), source)
		"MODES_CHOSEN":
			return int(entry.ctx.get("modes_said", 0))
		## ("the greatest number noted for it this turn": of the cards put into exile since ~ came, Bell Borca)
		"EXILED_HIGH":
			var high := 0
			for row in engine.state.exiled_mvs:
				if int(row["turn"]) == engine.state.turn_number and source != null and int(row["id"]) > source.object_id:
					high = maxi(high, int(row["mv"]))
			return high
	return OspreyEffects.value(ex, engine, entry, source, d)


## How many of the colors chosen for `by` something is.
static func hues_shared(o: GameObject, by: GameObject) -> int:
	if o == null or by == null:
		return 0
	var has := Array(o.colors_now()).map(func(c: Variant) -> String: return str(c))
	return (by.marks.get("hues", []) as Array).filter(func(h: Variant) -> bool: return has.has(str(h))).size()
