class_name TableView
extends RefCounted

const PHASE_NAMES := ["Untap", "Upkeep", "Draw", "Main", "Combat", "Main 2", "End"]
const YOU_EMBER := Color(0.42, 0.18, 0.08)
const RIVAL_TEAL := Color(0.18, 0.42, 0.48)

var you: Dictionary = {}
var rival: Dictionary = {}
## The rival seat before face-down cards are masked (host side only, for the rival's own client).
var rival_full: Dictionary = {}
## Your exile pile before the cards only the other player may look at are masked (host side only).
var you_exile: Array = []
var turn: int = 1
var active_is_you: bool = true
var phase_name_str: String = "Main"
var selected_id: String = ""
var you_drew_this_turn: bool = true
var stack: Array = []
var your_priority: bool = true
var can_attack: bool = false
var attacker_count: int = 0
var step_name: String = "Main"
var game_over: bool = false
var winners: Array = []
var prompt: String = ""
var history: Array = []
var coin_flip: bool = false
var flip_called: bool = false
var coin_heads: bool = true
var you_called_heads: bool = true
var first_is_you: bool = true
## The player who calls the coin is you (the guest calls it in an online match).
var caller_is_you: bool = true
var match_start: int = 0
## Whether each side has kept its opening hand (the match starts when both have).
var you_kept: bool = false
var rival_kept: bool = false
## The open pick screen (target, land question or engine choice) for each side, as plain data (see GameSession.prompt_for).
var you_prompt: Dictionary = {}
var rival_prompt: Dictionary = {}
## Online: this side picks its attackers client-side and must declare blockers (the host sets both).
var blocks_for_you: bool = false
## Who chooses how the other player's creatures block, when a card says so.
var block_boss_you: bool = false
var block_boss_rival: bool = false
var blocks_for_rival: bool = false
## Whose turn it is to click the library for the draw step (each side, as the host sees it).
var draw_waiting_you: bool = false
var draw_waiting_rival: bool = false
## Online: cards each side still has to put on the bottom after a mulligan.
var putback_you: int = 0
var putback_rival: int = 0
## You are choosing blockers against the opponent's attack.
var blocking_mode: bool = false
## You are picking attackers.
var attack_mode: bool = false
## Ids (as strings) of the planeswalkers and battles your creatures can attack instead of the player.
var attackable: Array = []
## Where the turn is: upkeep, draw, main1, combat, main2 or end. Drives the phase tracker.
var turn_track: String = "main1"


func header_text() -> String:
	var extra := ""
	if game_over:
		extra = " · GAME OVER"
	elif not stack.is_empty():
		var names: PackedStringArray = PackedStringArray()
		for card in stack:
			names.append(str(card.get("name", "spell")))
		extra = " · Stack: %s" % ", ".join(names)
	var where := phase_name_str
	if step_name != "" and step_name != phase_name_str and not step_name.begins_with("Main"):
		where = "%s: %s" % [phase_name_str, step_name]
	return "Turn %d — %s · %s%s" % [turn, active_name(), where, extra]


func phase_name() -> String:
	return phase_name_str


func active_name() -> String:
	return str(you.get("name", "You") if active_is_you else rival.get("name", "Rival"))


func find_card(card_id: String) -> Dictionary:
	for pile in [you.get("hand", []), you.get("lands", []), you.get("creatures", []), you.get("noncreatures", []), you.get("command", []), rival.get("hand", []), rival.get("lands", []), rival.get("creatures", []), rival.get("noncreatures", []), rival.get("command", []), stack,
			you.get("graveyard_cards", []), you.get("exile_cards", []), rival.get("graveyard_cards", []), rival.get("exile_cards", [])]:
		for card in pile:
			if str(card.get("id", "")) == card_id:
				return card
	return {}


func card_in_hand(card_id: String) -> Dictionary:
	for held in you.get("hand", []):
		if str(held.get("id", "")) == card_id:
			return held
	return {}


static func from_engine(engine: RulesEngine, session: GameSession) -> TableView:
	var v := TableView.new()
	if engine == null or engine.state == null:
		return v
	_legal_cache = {}
	_caching = true
	var st := engine.state
	v.turn = st.turn_number
	v.phase_name_str = _phase_label(st.phase)
	v.step_name = _step_label(st.step)
	v.game_over = engine.is_over()
	v.winners = st.winners.duplicate() if st.winners != null else []
	var seat := 0
	if session != null:
		seat = int(session.you_seat)
	v.active_is_you = st.active_player_id == seat
	v.your_priority = int(st.awaiting.get("player_id", -1)) == seat
	var tp := Time.get_ticks_usec()
	v.attacker_count = engine.legal_attacker_ids(seat).size()
	GameSession._perf_add("view.legal_attackers", tp)
	v.attackable = engine.AttackTargets.open_to(engine, seat).map(func(i: int) -> String: return str(i)) if st.active_player_id == seat else []
	v.turn_track = _track_of(st.phase)
	v.can_attack = v.attacker_count > 0 and st.active_player_id == seat and (
		st.step == EngineEnums.Step.DECLARE_ATTACKERS or st.phase == EngineEnums.Phase.MAIN_1
	)
	if session != null:
		v.selected_id = session.selected_id
		v.you_drew_this_turn = not session.pending_draw_anim
		tp = Time.get_ticks_usec()
		v.prompt = session.prompt_text()
		GameSession._perf_add("view.prompt_text", tp)
		v.history = session.history.lines
		v.coin_flip = session.match_start == GameSession.MatchStart.COIN_FLIP
		v.flip_called = session.flip_called
		v.coin_heads = session.coin_heads
		v.you_called_heads = session.you_called_heads
		v.first_is_you = session.first_player == session.you_seat
		v.caller_is_you = session.flip_caller == session.you_seat
		v.match_start = session.match_start
		v.you_kept = bool(session.kept.get(seat, false))
		v.rival_kept = bool(session.kept.get(1 - seat if seat < 2 else 0, false))
		tp = Time.get_ticks_usec()
		v.you_prompt = session.prompt_for(seat) if session.at_table(seat) else {}
		GameSession._perf_add("view.prompt_for", tp)
		v.blocks_for_you = session.blocks_seat == seat and session.at_table(seat)
		var boss := engine.block_boss() if session.blocks_seat >= 0 and engine.blocks_defender() != engine.block_boss() else -1
		v.block_boss_you = boss == seat
		v.block_boss_rival = boss == (1 - seat if seat < 2 else 0)
		v.putback_you = int(session.put_back_need.get(seat, 0))
		v.putback_rival = int(session.put_back_need.get(1 - seat if seat < 2 else 0, 0))
		v.draw_waiting_you = engine.state.draw_pending and engine.state.active_player_id == seat
		v.draw_waiting_rival = engine.state.draw_pending and engine.state.active_player_id == (1 - seat if seat < 2 else 0)
		v.blocks_for_rival = session.skip_ai and session.blocks_seat == (1 - seat if seat < 2 else 0) and not session.at_table(1 - seat if seat < 2 else 0)
		if session.skip_ai and not session.at_table(1 - seat if seat < 2 else 0):
			v.rival_prompt = session.prompt_for(1 - seat if seat < 2 else 0)
		v.blocking_mode = session.awaiting_blocks
		v.attack_mode = session.choosing_attackers
	var cat := _catalog()
	var other := 1 if seat == 0 else 0
	tp = Time.get_ticks_usec()
	v.you = _player_dict(engine, seat, cat)
	## The other player's face-down permanents show as nameless 2/2s here; the unmasked seat is kept for the network, so that
	## player's own client can still look at their cards.
	v.rival_full = _player_dict(engine, other, cat)
	v.rival = _masked_board(v.rival_full, seat)
	v.you_exile = v.you.get("exile_cards", [])
	v.you["exile_cards"] = _seen_exile(v.you_exile, seat)
	GameSession._perf_add("view.player_dicts", tp)
	var can_act := session != null and session.match_start == GameSession.MatchStart.MAIN_GAME \
		and not session.draw_waiting() and not session.awaiting_blocks and not session.choosing_attackers and session.at_table(seat)
	tp = Time.get_ticks_usec()
	_mark_playable(engine, seat, v.you, can_act, v.rival)
	GameSession._perf_add("view.mark_playable", tp)
	v.stack = _stack_cards(engine, cat)
	_caching = false
	_legal_cache = {}
	return v


func to_plain() -> Dictionary:
	return {
		you = you,
		rival = rival,
		turn = turn,
		active_is_you = active_is_you,
		phase_name_str = phase_name_str,
		selected_id = selected_id,
		you_drew_this_turn = you_drew_this_turn,
		stack = stack,
		your_priority = your_priority,
		can_attack = can_attack,
		attacker_count = attacker_count,
		step_name = step_name,
		game_over = game_over,
		winners = winners,
		prompt = prompt,
		match_start = match_start,
		coin_flip = coin_flip,
		flip_called = flip_called,
		coin_heads = coin_heads,
		you_called_heads = you_called_heads,
		first_is_you = first_is_you,
		caller_is_you = caller_is_you,
		you_kept = you_kept,
		you_prompt = you_prompt,
		rival_prompt = rival_prompt,
		blocks_for_you = blocks_for_you,
		block_boss_you = block_boss_you,
		block_boss_rival = block_boss_rival,
		blocks_for_rival = blocks_for_rival,
		draw_waiting_you = draw_waiting_you,
		putback_you = putback_you,
		putback_rival = putback_rival,
		draw_waiting_rival = draw_waiting_rival,
		rival_kept = rival_kept,
		blocking_mode = blocking_mode,
		attack_mode = attack_mode,
		attackable = attackable,
		turn_track = turn_track,
	}


## Same shape as to_plain(), but with `you`'s hand replaced by
## face-down placeholders. Use this (never to_plain()) for anything
## that crosses the network: `you` is *our own* hand from the host's
## perspective, which becomes the *opponent's* hand once the remote
## client swaps you/rival on receipt (see GameNet.receive_view). The
## remote client must never receive real card data for a hand that
## isn't theirs, even if the UI only ever renders it as a count.
func to_plain_for_remote() -> Dictionary:
	var d := to_plain()
	d.you = _redacted_player(you, int(rival_full.get("seat", -2)))
	## The guest's own face-down permanents are theirs to look at (CR 708.3): send the unmasked seat, not the host's masked view.
	if not rival_full.is_empty():
		d.rival = rival_full.duplicate(false)
		var guest := int(rival_full.get("seat", -1))
		d.rival["exile_cards"] = _seen_exile(rival_full.get("exile_cards", []), guest)
		## (and the cards of the host's that only the guest may look at)
		if not you_exile.is_empty():
			d.you["exile_cards"] = _seen_exile(you_exile, guest)
	d.you_prompt = {}  ## the host's own question (it may show hidden cards) never goes to the guest
	return d


## The players who may look at a face-down permanent they don't control.
static func _peekers(engine: RulesEngine, obj: GameObject) -> Array:
	var out: Array = []
	for pair in RulesEngine.RuleWords.standing(engine.state, "peek"):
		if str(pair[1]["peek"]) == "FACE_DOWN" and (pair[0] as GameObject).controller_id != obj.controller_id:
			out.append((pair[0] as GameObject).controller_id)
	return out


## What the other player is allowed to see of a face-down permanent (CR 708.2): a nameless 2/2 creature, no rules text, no art.
static func masked_face_down(card: Dictionary, viewer: int = -2) -> Dictionary:
	if not bool(card.get("face_down", false)):
		return card
	## ("You may look at face-down creatures you don't control any time.")
	if (card.get("seen_by", []) as Array).any(func(p: Variant) -> bool: return int(p) == viewer):
		return card
	var out := card.duplicate(true)
	out.cardId = ""
	out.name = "Face-down creature"
	out.type = "Creature"
	out.text = ""
	out.mana_cost = ""
	out.color = ""
	out.kind = "spell"
	out.cmc = 0
	out.power = "2"
	out.toughness = "2"
	out.badge = "face down  2/2"
	out.scryfall_id = ""
	out.imageUrl = ""
	out.images = {}
	out.playable = false
	out.commander_tax = 0
	out.masked = true
	return out


## A player's board as the OTHER player (`viewer`) sees it: face-down permanents and face-down exiled cards are masked.
static func _masked_board(p: Dictionary, viewer: int = -2) -> Dictionary:
	var out := p.duplicate(false)
	for key in ["creatures", "noncreatures", "lands"]:
		var pile: Array = []
		for c in p.get(key, []):
			pile.append(masked_face_down(c, viewer))
		out[key] = pile
	out["exile_cards"] = _seen_exile(p.get("exile_cards", []), viewer)
	return out


## The cards in an exile pile as `viewer` sees them: a card exiled face down shows only to the player who may look at it (CR 406.3), who isn't
## always its owner ("look at the top card of that player's library, then exile it face down"). Everyone else gets a card back.
static func _seen_exile(cards: Array, viewer: int) -> Array:
	return cards.map(func(c: Dictionary) -> Dictionary:
		return c if not c.has("looker") or int(c["looker"]) == viewer or bool(c.get("hidden", false)) \
			else {hidden = true, id = str(c.get("id", "")), looker = int(c["looker"])})


static func _hand_cards(engine: RulesEngine, player_id: int, cat: Variant) -> Array:
	var out: Array = _zone_cards(engine, EngineEnums.ZoneId.HAND, player_id, cat)
	var ids: Array = Array(engine.state.zones.get_zone(EngineEnums.ZoneId.HAND, player_id).object_ids)
	for i in mini(out.size(), ids.size()):
		if out[i] is Dictionary and AbilityExecutor.HemEffects.NookEffects.BrimEffects.CrestEffects.DuneEffects.MireEffects.LarkEffects.WrenEffects.FinchEffects.held_open(engine.state, engine.state.objects.get(int(ids[i]))):
			(out[i] as Dictionary)["held_open"] = true
		if out[i] is Dictionary and GameSession.is_powder(engine.state.objects.get(ids[i])):
			(out[i] as Dictionary)["powder"] = true
	return out


static func _redacted_player(p: Dictionary, viewer: int = -2) -> Dictionary:
	var out := _masked_board(p.duplicate(true), viewer)
	if not bool(p.get("hand_public", false)):
		out.hand = _redacted_hand(p.get("hand", []))
	## The top card of a library is private unless the player plays with it revealed.
	if not bool(p.get("library_top_public", false)):
		out.library_top = {}
	## (unless this one may look at it: "you may look at the top card of their library any time")
	var lent: Dictionary = p.get("library_top_for", {})
	out.library_top_for = {viewer: lent[viewer]} if lent.has(viewer) else {}
	## A hideaway card in exile is hidden from the other player.
	var pile: Array = []
	for c in out.get("exile_cards", []):
		if bool((c as Dictionary).get("hideaway", false)):
			pile.append({hidden = true, id = str((c as Dictionary).get("id", "")), hideaway = true})
		else:
			pile.append(c)
	out.exile_cards = pile
	return out


static func _redacted_hand(hand: Array) -> Array:
	var out: Array = []
	for i in hand.size():
		## (one card may have to stay revealed: Firestorm Phoenix)
		out.append(hand[i] if hand[i] is Dictionary and bool((hand[i] as Dictionary).get("held_open", false)) else {hidden = true, id = "hidden_%d" % i})
	return out


static func from_plain(d: Dictionary) -> TableView:
	var v := TableView.new()
	v.you = d.get("you", {})
	v.rival = d.get("rival", {})
	v.turn = int(d.get("turn", 1))
	v.active_is_you = bool(d.get("active_is_you", true))
	v.phase_name_str = str(d.get("phase_name_str", "Main"))
	v.selected_id = str(d.get("selected_id", ""))
	v.you_drew_this_turn = bool(d.get("you_drew_this_turn", true))
	v.stack = d.get("stack", [])
	v.your_priority = bool(d.get("your_priority", true))
	v.can_attack = bool(d.get("can_attack", false))
	v.attacker_count = int(d.get("attacker_count", 0))
	v.step_name = str(d.get("step_name", "Main"))
	v.game_over = bool(d.get("game_over", false))
	v.winners = d.get("winners", [])
	v.prompt = str(d.get("prompt", ""))
	v.match_start = int(d.get("match_start", 0))
	v.coin_flip = bool(d.get("coin_flip", false))
	v.flip_called = bool(d.get("flip_called", false))
	v.coin_heads = bool(d.get("coin_heads", true))
	v.you_called_heads = bool(d.get("you_called_heads", true))
	v.first_is_you = bool(d.get("first_is_you", true))
	v.caller_is_you = bool(d.get("caller_is_you", true))
	v.you_kept = bool(d.get("you_kept", false))
	v.you_prompt = d.get("you_prompt", {})
	v.rival_prompt = d.get("rival_prompt", {})
	v.blocks_for_you = bool(d.get("blocks_for_you", false))
	v.block_boss_you = bool(d.get("block_boss_you", false))
	v.block_boss_rival = bool(d.get("block_boss_rival", false))
	v.blocks_for_rival = bool(d.get("blocks_for_rival", false))
	v.draw_waiting_you = bool(d.get("draw_waiting_you", false))
	v.putback_you = int(d.get("putback_you", 0))
	v.putback_rival = int(d.get("putback_rival", 0))
	v.draw_waiting_rival = bool(d.get("draw_waiting_rival", false))
	v.rival_kept = bool(d.get("rival_kept", false))
	v.blocking_mode = bool(d.get("blocking_mode", false))
	v.attack_mode = bool(d.get("attack_mode", false))
	v.attackable = d.get("attackable", [])
	v.turn_track = str(d.get("turn_track", "main1"))
	return v


## An empty table to draw before the first real view arrives (an online guest waiting for the host).
static func waiting() -> TableView:
	var v := TableView.new()
	v.you = _blank_player("You")
	v.rival = _blank_player("Rival")
	v.prompt = "Waiting for the host…"
	v.active_is_you = false
	return v


static func _blank_player(player_name: String) -> Dictionary:
	return {
		name = player_name, seat = -1, subtitle = "", life = 40, library = 0, library_top = {}, library_top_public = false, library_top_for = {},
		graveyard = 0, exile = 0, command = [], creatures = [], noncreatures = [], lands = [], hand = [],
		untapped_lands = 0, mana = 0, status = "", identity = [], mulligans = 0, graveyard_cards = [], exile_cards = [],
		cmdr_damage = [], cmdr_need = 21, lost = false, lose_reason = "", hand_public = false,
	}


static func _player_dict(engine: RulesEngine, player_id: int, cat: Object) -> Dictionary:
	var p: PlayerState = engine.state.players[player_id] if player_id < engine.state.players.size() else PlayerState.new()
	var creatures: Array = []
	var noncreatures: Array = []
	var lands: Array = []
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf != null:
		for oid in bf.object_ids:
			var obj: GameObject = engine.state.objects.get(oid)
			if obj == null or obj.controller_id != player_id:
				continue
			var d := _card_dict(engine, obj, cat)
			var kind := str(d.get("kind", "spell"))
			if kind == "land":
				lands.append(d)
			elif obj.definition is CardDefinition and (obj.definition as CardDefinition).is_creature():
				creatures.append(d)
			else:
				noncreatures.append(d)
	return {
		name = p.name,
		seat = player_id,
		subtitle = "",
		life = p.life,
		library = engine.library_size(player_id),
		library_top = _revealed_top(engine, player_id, cat),
		library_top_public = _top_is_public(engine, player_id),
		library_top_for = _top_lent(engine, player_id, cat),
		hand_public = OracleIr.FixedWords.shown_hand(engine, player_id),
		graveyard = engine.state.zones.get_zone(EngineEnums.ZoneId.GRAVEYARD, player_id).size(),
		exile = engine.state.zones.get_zone(EngineEnums.ZoneId.EXILE, player_id).size(),
		command = _zone_cards(engine, EngineEnums.ZoneId.COMMAND, player_id, cat) + _emblem_cards(engine, player_id, cat),
		creatures = creatures,
		noncreatures = noncreatures,
		lands = lands,
		hand = _hand_cards(engine, player_id, cat),
		untapped_lands = _untapped_lands(lands),
		mana = (p.mana as ManaPool).total() if p.mana is ManaPool else 0,
		status = _status(engine, player_id),
		identity = engine.commander_identity(player_id),
		mulligans = p.mulligan_count,
		graveyard_cards = _zone_cards(engine, EngineEnums.ZoneId.GRAVEYARD, player_id, cat),
		exile_cards = _exile_cards(engine, player_id, cat),
		cmdr_damage = _commander_damage(p),
		cmdr_need = engine.state.rules.commander_damage_to_lose if engine.state.rules else 21,
		lost = p.lost,
		lose_reason = _lose_reason(engine, p),
	}


## Commander damage this player has taken, one entry per opposing commander: [{name, amount}] (CR 903.10a).
static func _commander_damage(p: PlayerState) -> Array:
	var out: Array = []
	for k in p.commander_damage_from.keys():
		var amount := int(p.commander_damage_from[k])
		if amount > 0:
			out.append({name = str(k).substr(str(k).find(":") + 1), amount = amount})
	return out


## Why this player lost, for the game-over banner ("" while they are still in).
static func _lose_reason(engine: RulesEngine, p: PlayerState) -> String:
	if not p.lost:
		return ""
	var need := engine.state.rules.commander_damage_to_lose if engine.state.rules else 21
	for k in p.commander_damage_from.keys():
		if int(p.commander_damage_from[k]) >= need:
			return "%d commander damage from %s" % [int(p.commander_damage_from[k]), str(k).substr(str(k).find(":") + 1)]
	if p.poison >= 10:
		return "%d poison counters" % p.poison
	if p.life <= 0:
		return "life reached %d" % p.life
	return "drew from an empty library"


## The player's designations and counters for the life box: poison, monarch, the initiative, speed, dungeon room,
## the Ring, emblems, and (shown for both) day or night.
static func _status(engine: RulesEngine, player_id: int) -> String:
	var st := engine.state
	if player_id >= st.players.size():
		return ""
	var p: PlayerState = st.players[player_id]
	var parts: PackedStringArray = []
	if engine.driver_of(player_id) != player_id:
		parts.append("Played by %s" % st.players[engine.driver_of(player_id)].name)
	if p.poison > 0:
		parts.append("☠%d" % p.poison)
	if p.rad > 0:
		parts.append("☢%d" % p.rad)
	if p.energy > 0:
		parts.append("⚡%d" % p.energy)
	if p.experience > 0:
		parts.append("Experience %d" % p.experience)
	if p.tickets > 0:
		parts.append("%d ticket%s" % [p.tickets, "" if p.tickets == 1 else "s"])
	if p.attractions_ready:
		parts.append("%d Attraction%s left" % [p.attraction_deck.size(), "" if p.attraction_deck.size() == 1 else "s"])
	if p.contract_by >= 0:
		parts.append("Contract counter")
	if p.enduring_story:
		parts.append("Enduring story")
	if st.monarch_id == player_id:
		parts.append("Monarch")
	if st.initiative_id == player_id:
		parts.append("Initiative")
	if p.speed > 0:
		parts.append("Speed %d" % p.speed)
	if p.dungeon != "":
		parts.append("%s: %s" % [p.dungeon.capitalize(), p.dungeon_room.capitalize()])
	if p.ring_level > 0:
		parts.append("Ring %d" % p.ring_level)
	var em := 0
	for e in st.emblems:
		if e is Dictionary and int((e as Dictionary).get("player_id", -1)) == player_id:
			em += 1
	if em > 0:
		parts.append("%d emblem%s" % [em, "s" if em > 1 else ""])
	if st.day_night != "":
		parts.append(st.day_night.capitalize())
	return " · ".join(parts)


## Which phase chip lights up in the tracker.
static func _track_of(phase: int) -> String:
	match phase:
		EngineEnums.Phase.UNTAP, EngineEnums.Phase.UPKEEP:
			return "upkeep"
		EngineEnums.Phase.DRAW:
			return "draw"
		EngineEnums.Phase.MAIN_1:
			return "main1"
		EngineEnums.Phase.COMBAT:
			return "combat"
		EngineEnums.Phase.MAIN_2:
			return "main2"
		_:
			return "end"


## Marks the hand and command-zone cards you could play right now (gold border on the table).
## Playable = the rules allow it at this moment (timing, land drop, priority) AND your untapped mana
## sources and floating mana can pay its cost, colors included (commander tax is added as generic).
static func _mark_playable(engine: RulesEngine, seat: int, you: Dictionary, can_act: bool, rival_side: Dictionary = {}) -> void:
	var castable := {}
	var land_plays := {}
	var mana_now := {}
	if can_act:
		for act in engine.legal_actions(seat):
			var ga := act as GameAction
			if ga == null:
				continue
			if ga.kind == GameAction.Kind.CAST_SPELL or ga.kind == GameAction.Kind.PLAY_LAND:
				(castable.get_or_add(ga.object_id, {}) as Dictionary)[KeywordRules.side_of(ga.extra)] = true
			if ga.kind == GameAction.Kind.PLAY_LAND:
				land_plays[ga.object_id] = true
			if ga.kind == GameAction.Kind.ACTIVATE_MANA_ABILITY:
				mana_now[ga.object_id] = true
	for key in ["hand", "command"]:
		for card in you.get(key, []):
			var ok: bool = castable.has(int(str(card.get("id", "0"))))
			if ok and str(card.get("kind", "")) != "land":
				## Playable only when some way of casting it is payable now: colors, hybrid/Phyrexian, convoke, delve,
				## commander tax and cost reductions are all inside kw.plan / kw.afford.
				var card_obj: GameObject = engine.state.objects.get(int(str(card.get("id", "0"))))
				var opts: Array = engine.kw.affordable_options(seat, card_obj) if card_obj != null else []
				opts = opts.filter(func(o: Dictionary) -> bool: return (castable[card_obj.object_id] as Dictionary).has(KeywordRules.side_of(o["extra"])))
				ok = not opts.is_empty() or land_plays.has(int(str(card.get("id", "0"))))
				card["cast_option_count"] = opts.size()
				card["cost_note"] = "Cost: %s  ·  Your mana: %s" % [str(card.get("mana_cost", "")), engine.mana_summary(seat)]
			if bool(card.get("emblem", false)):
				var em: GameObject = engine.state.objects.get(int(str(card.get("id", "0"))))
				ok = can_act and em != null and (mana_now.has(em.object_id) or engine._active_abilities(em).any(func(a: Variant) -> bool:
					return (a as Ability).is_activated() and engine._activation_reason(em, a) == "LEGAL"))
				if bool(card.get("companion", false)):
					ok = can_act and engine.kw.special_actions(seat).any(func(a: GameAction) -> bool: return a.object_id == em.object_id)
			card["playable"] = ok
	## Cards you can play from a graveyard or exile, yours or the other player's ("you may play that card this turn"): the table points at the pile.
	for side in [you, rival_side]:
		for key2 in ["graveyard_cards", "exile_cards"] + (["hand"] if side == rival_side else []):
			for card2 in (side as Dictionary).get(key2, []):
				var pid2 := int(str((card2 as Dictionary).get("id", "0")))
				if castable.has(pid2):
					card2["playable"] = land_plays.has(pid2) or not engine.kw.affordable_options(seat, engine.state.objects.get(pid2)).is_empty()


static func _zone_cards(engine: RulesEngine, zone_id: int, player_id: int, cat: Object) -> Array:
	var out: Array = []
	var z: Zone = engine.state.zones.get_zone(zone_id, player_id)
	if z == null:
		return out
	for oid in z.object_ids:
		var obj: GameObject = engine.state.objects.get(oid)
		if obj != null:
			out.append(_card_dict(engine, obj, cat))
	return out


## A player's emblems with something to activate (CR 114.4, "Tap an untapped artifact you control: This emblem deals 1 damage to any target."):
## they sit beside the commander, marked `emblem`, so they can be clicked.
static func _emblem_cards(engine: RulesEngine, player_id: int, cat: Object) -> Array:
	var out: Array = []
	## (and the companion waiting outside the game)
	var friend: GameObject = engine.state.objects.get(engine.state.players[player_id].companion)
	if friend != null:
		var waits := _card_dict(engine, friend, cat)
		waits["emblem"] = true
		waits["companion"] = true
		out.append(waits)
	for row in engine.state.emblems:
		var o: GameObject = engine.state.objects.get(int((row as Dictionary).get("object_id", 0))) if row is Dictionary else null
		if o == null or o.controller_id != player_id or not (o.definition is CardDefinition):
			continue
		if (o.definition as CardDefinition).abilities.any(func(a: Variant) -> bool: return a is Ability and ((a as Ability).is_activated() or (a as Ability).is_mana())):
			var card := _card_dict(engine, o, cat)
			card["emblem"] = true
			out.append(card)
	return out


static func _card_dict(engine: RulesEngine, obj: GameObject, cat: Object) -> Dictionary:
	var def: CardDefinition = obj.definition as CardDefinition if obj.definition is CardDefinition else null
	var is_land := def != null and def.is_land() and not def.is_creature()
	var snap: Dictionary = engine.layers.snapshot(engine.state, obj) if engine.layers != null else {}
	var type_line := str(snap.get("type_line", def.type_line if def else ""))
	## Asked once here instead of once per field: each engine.is_creature_now / has_keyword call is another layer snapshot.
	var on_bf := obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	var creature_now := type_line.contains("Creature") if on_bf else (def != null and def.is_creature())
	var has_haste := false
	if on_bf and obj.summoned_this_turn:
		for kw in snap.get("keywords", PackedStringArray()):
			if str(kw).to_lower() == "haste":
				has_haste = true
	var d := {
		id = str(obj.object_id),
		instanceId = obj.instance_uuid if obj.instance_uuid != "" else str(obj.object_id),
		cardId = def.oracle_id if def else "",
		linked_from = str(obj.linked_from) if obj.linked_from != 0 else "",
		name = def.name if def else "",
		type = type_line,
		text = def.oracle_text if def else "",
		mana_cost = def.mana_cost if def else "",
		color = _color(def),
		kind = "land" if is_land else "spell",
		## (a modal double-faced card in hand: either face can be played, so a click asks which)
		two_faces = def != null and def.modal_dfc and not on_bf,
		cmc = def.cmc if def else 0,
		tapped = obj.tapped,
		sick = obj.summoned_this_turn,
		zone = _zone_key(obj.zone),
		power = str(snap.get("power", "")) if def != null and creature_now else "",
		toughness = str(snap.get("toughness", "")) if def != null and creature_now else "",
		counters = obj.counters.duplicate(),
		## Its keywords right now (printed and granted, CR 613): the table explains each one on hover and in the inspector.
		keywords = Array(snap.get("keywords", PackedStringArray())) if on_bf else (Array(def.keywords) if def != null else []),
		badge = _badge(engine, obj, snap, creature_now) if on_bf else "",
		is_token = obj.is_token,
		face_down = obj.face_down,
		seen_by = _peekers(engine, obj) if obj.face_down else [],
		attacking = _is_attacking(engine, obj),
		## CR 302.6: a creature can't attack unless you've controlled it since your turn began.
		summoning_sick = on_bf and obj.summoned_this_turn and creature_now and not has_haste,
		ready_to_attack = on_bf and _legal_attackers(engine, obj.controller_id).has(obj.object_id),
		blocking = _blocking_target(engine, obj),
		scryfall_id = "",
		imageUrl = "",
		images = {},
		playable = false,
		commander_tax = 0,
	}
	## A Room shows the whole card, and which of its doors are open.
	var rooms := engine.kw.Rooms
	if rooms.whole(obj) != null:
		d["name"] = rooms.whole(obj).name
		d["text"] = rooms.text_of(engine, obj)
		d["doors"] = rooms.doors(obj)
	## CR 903.8: each earlier cast of a commander from the command zone adds {2}.
	if obj.zone == EngineEnums.ZoneId.COMMAND and def != null and obj.owner_id < engine.state.players.size():
		var ckey := def.oracle_id if def.oracle_id != "" else def.name
		var casts := int(engine.state.players[obj.owner_id].commander_cast_count.get(ckey, 0))
		d["commander_tax"] = casts * engine.state.rules.commander_tax_step
	if cat != null and cat.has_method("find_by_name"):
		var found: Variant = cat.find_by_name(str(d.name))
		if found is Dictionary and not (found as Dictionary).is_empty():
			var row: Dictionary = found
			d["scryfall_id"] = str(row.get("id", ""))
			d["cardId"] = str(row.get("oracle_id", d.cardId))
			var imgs: Variant = row.get("images", {})
			## A double-faced card with its back face up (transformed, a modal back face): that face's own picture, cached apart
			## from the front's (the "-back" id keeps the two files separate).
			var faces: Variant = row.get("faces", [])
			if faces is Array and (faces as Array).size() >= 2:
				for fi in range(1, (faces as Array).size()):
					var face: Variant = (faces as Array)[fi]
					if face is Dictionary and str((face as Dictionary).get("name", "")) == str(d.name) and (face as Dictionary).get("images") is Dictionary:
						imgs = (face as Dictionary)["images"]
						d["scryfall_id"] = str(row.get("id", "")) + "-back%d" % fi
			## The printing the deck list chose (Moxfield / Archidekt / "(C21) 263" in a text list): its own art.
			var pimgs := printing_images(obj.printing, str(d["scryfall_id"]).contains("-back"))
			if not pimgs.is_empty():
				imgs = pimgs
				d["scryfall_id"] = str(pimgs.get("cache_id", d["scryfall_id"]))
			if imgs is Dictionary:
				d["images"] = imgs
				d["imageUrl"] = str((imgs as Dictionary).get("normal", (imgs as Dictionary).get("small", "")))
			if str(d.get("mana_cost", "")) == "" and row.has("mana_cost"):
				d["mana_cost"] = str(row.get("mana_cost", ""))
	## The stickers on it (its name grows by the words, once the picture of the printed card is found), and an Attraction's lit numbers.
	if engine.state.stickered and not obj.face_down:
		var stuck := KeywordRules.Fair.on(engine.state, obj)
		if obj.marks.has("named"):
			d["name"] = KeywordRules.Fair.name_of(obj)
		if not stuck.is_empty():
			d["name"] = KeywordRules.Fair.name_of(obj)
			d["text"] = "%s\nStickers: %s" % [str(d["text"]), "; ".join(PackedStringArray(stuck.map(func(st: Dictionary) -> String: return KeywordRules.Fair.label(st))))]
	if def != null and not def.lights.is_empty():
		d["text"] = "%s\nLit: %s" % [str(d["text"]), ", ".join(PackedStringArray(Array(def.lights).map(func(n: int) -> String: return str(n))))]
	return d


## Picture links for one printing ({set, collector_number, scryfall_id}), and "cache_id" (the file name the art is kept under):
## with a Scryfall id, Scryfall's image links (front or back face); with only set and number, the API link that answers with
## the picture (format=image). {} when the printing names neither.
static func printing_images(printing: Dictionary, back: bool) -> Dictionary:
	var sid := str(printing.get("scryfall_id", ""))
	var face := "back" if back else "front"
	if sid.length() >= 8:
		var base := "https://cards.scryfall.io/%s/" + face + "/%s/%s/%s.jpg"
		var out := {"cache_id": "print-%s-%s" % [sid, face]}
		for v in ["small", "normal", "large", "art_crop"]:
			out[v] = base % [v, sid.substr(0, 1), sid.substr(1, 1), sid]
		return out
	var set_code := str(printing.get("set", "")).uri_encode()
	var cn := str(printing.get("collector_number", "")).uri_encode()
	if set_code == "" or cn == "":
		return {}
	var api := "https://api.scryfall.com/cards/%s/%s?format=image&version=%s" + ("&face=back" if back else "")
	var out2 := {"cache_id": "print-%s-%s-%s" % [set_code, cn, face]}
	for v2 in ["small", "normal", "large", "art_crop"]:
		out2[v2] = api % [set_code, cn, v2]
	return out2


## A short line drawn on a permanent: loyalty, counters, current P/T and what it is attached to or marked with.
static func _badge(engine: RulesEngine, obj: GameObject, snap: Dictionary, creature_now: bool) -> String:
	var parts: PackedStringArray = []
	if obj.counters.has("loyalty"):
		parts.append("◆%d" % int(obj.counters["loyalty"]))
	if _is_attacking(engine, obj):
		var goal := engine.AttackTargets.thing(engine, obj.object_id)
		if goal != null and goal.definition is CardDefinition:
			parts.append("attacks %s" % (goal.definition as CardDefinition).name)
	## A Class starts at level 1 with no counter (CR 716.2): show "Level N".
	var is_class := obj.definition is CardDefinition and (obj.definition as CardDefinition).type_line.contains("Class")
	if is_class:
		parts.append("Level %d" % (1 + int(obj.counters.get("level", 0))))
	for k in obj.counters.keys():
		var n := int(obj.counters[k])
		if str(k) == "loyalty" or n == 0 or (is_class and str(k) == "level"):
			continue
		parts.append("%s×%d" % [str(k), n])
	if creature_now:
		parts.append("%d/%d" % [int(snap.get("power", 0)), int(snap.get("toughness", 0))])
	if obj.attached_to != 0 and engine.state.objects.has(obj.attached_to):
		var host: GameObject = engine.state.objects[obj.attached_to]
		if host.definition is CardDefinition:
			parts.append("on %s" % (host.definition as CardDefinition).name)
	## A Curse shows whom it enchants.
	var cursed := TargetingManager.decode_player(obj.attached_to)
	if cursed >= 0 and cursed < engine.state.players.size():
		parts.append("on %s" % str(engine.state.players[cursed].name))
	if obj.face_down:
		parts.append("face down")
	## "As ~ enters, choose a card name" (Pithing Needle): the name is public.
	if obj.chosen_name != "":
		parts.append("Named: %s" % obj.chosen_name)
	for flag in engine.designations(obj):
		parts.append(str(flag))
	return "  ".join(parts).strip_edges()


static func _is_attacking(engine: RulesEngine, obj: GameObject) -> bool:
	if engine.state.phase != EngineEnums.Phase.COMBAT or not (engine.state.combat is CombatState):
		return false
	return (engine.state.combat as CombatState).attacker_ids.has(obj.object_id)


## Id (as a string) of the attacker this creature blocks, or "".
static func _blocking_target(engine: RulesEngine, obj: GameObject) -> String:
	if engine.state.phase != EngineEnums.Phase.COMBAT or not (engine.state.combat is CombatState):
		return ""
	var blocks: Dictionary = (engine.state.combat as CombatState).blockers
	for aid in blocks.keys():
		var group: Variant = blocks[aid]
		if group is Array and (group as Array).has(obj.object_id):
			return str(aid)
	return ""


static func _color(def: CardDefinition) -> Color:
	if def == null:
		return Color(0, 0, 0, 0.35)
	if def.name.find("Krenko") >= 0 or def.name.find("Goblin") >= 0:
		return YOU_EMBER
	if def.name.find("Talrand") >= 0 or def.name.find("Drake") >= 0:
		return RIVAL_TEAL
	if def.color_identity.has("U"):
		return RIVAL_TEAL
	if def.color_identity.has("R"):
		return YOU_EMBER
	return Color(0, 0, 0, 0.35)


static func _stack_cards(engine: RulesEngine, cat: Object) -> Array:
	var out: Array = []
	if engine.state.stack == null or not (engine.state.stack is MagicStack):
		return out
	var stack := engine.state.stack as MagicStack
	for entry in stack.entries:
		var e := entry as StackEntry
		if e == null:
			continue
		if e.object_id != 0 and engine.state.objects.has(e.object_id):
			out.append(_card_dict(engine, engine.state.objects[e.object_id], cat))
		else:
			var src: GameObject = engine.state.objects.get(e.source_id)
			var nm := "Ability"
			if src != null and src.definition is CardDefinition:
				nm = (src.definition as CardDefinition).name
			out.append({
				id = "stack-%d" % e.stack_id,
				name = nm,
				type = "on the stack",
				text = str(e.ability_id),
				zone = "stack",
			})
	return out


static func _untapped_lands(lands: Array) -> int:
	var n := 0
	for card in lands:
		if not bool(card.get("tapped", false)):
			n += 1
	return n


static func _step_label(step: int) -> String:
	match step:
		EngineEnums.Step.UNTAP:
			return "Untap"
		EngineEnums.Step.UPKEEP:
			return "Upkeep"
		EngineEnums.Step.DRAW:
			return "Draw"
		EngineEnums.Step.PRECOMBAT_MAIN:
			return "Main"
		EngineEnums.Step.BEGIN_COMBAT:
			return "Begin Combat"
		EngineEnums.Step.DECLARE_ATTACKERS:
			return "Declare Attackers"
		EngineEnums.Step.DECLARE_BLOCKERS:
			return "Declare Blockers"
		EngineEnums.Step.COMBAT_DAMAGE:
			return "Combat Damage"
		EngineEnums.Step.END_COMBAT:
			return "End Combat"
		EngineEnums.Step.POSTCOMBAT_MAIN:
			return "Main 2"
		EngineEnums.Step.END:
			return "End"
		EngineEnums.Step.CLEANUP:
			return "Cleanup"
		_:
			return "Main"


static func _zone_key(zone_id: int) -> String:
	match zone_id:
		EngineEnums.ZoneId.LIBRARY:
			return "library"
		EngineEnums.ZoneId.HAND:
			return "hand"
		EngineEnums.ZoneId.BATTLEFIELD:
			return "battlefield"
		EngineEnums.ZoneId.GRAVEYARD:
			return "graveyard"
		EngineEnums.ZoneId.EXILE:
			return "exile"
		EngineEnums.ZoneId.STACK:
			return "stack"
		EngineEnums.ZoneId.COMMAND:
			return "command"
		_:
			return "unknown"


static func _phase_label(phase: int) -> String:
	match phase:
		EngineEnums.Phase.UNTAP:
			return "Untap"
		EngineEnums.Phase.UPKEEP:
			return "Upkeep"
		EngineEnums.Phase.DRAW:
			return "Draw"
		EngineEnums.Phase.MAIN_1:
			return "Main"
		EngineEnums.Phase.COMBAT:
			return "Combat"
		EngineEnums.Phase.MAIN_2:
			return "Main 2"
		EngineEnums.Phase.ENDING:
			return "End"
		_:
			return "Main"


static func _catalog() -> Object:
	var loop := Engine.get_main_loop()
	if loop is SceneTree:
		var root := (loop as SceneTree).root
		if root != null:
			return root.get_node_or_null("ScryfallCatalog")
	return null


## The cards in a player's exile pile. A hideaway card is flagged (`hideaway`) so only its owner's screen shows it.
static func _exile_cards(engine: RulesEngine, player_id: int, cat: Object) -> Array:
	var hidden := {}
	for oid in engine.state.objects.keys():
		var o: GameObject = engine.state.objects[oid]
		if o != null and o.hideaway_card != 0:
			hidden[o.hideaway_card] = true
	var out := _zone_cards(engine, EngineEnums.ZoneId.EXILE, player_id, cat)
	for c in out:
		var cid := int(str((c as Dictionary).get("id", "0")))
		(c as Dictionary)["hideaway"] = hidden.has(cid)
		var co: GameObject = engine.state.objects.get(cid)
		if co != null and co.face_down:
			(c as Dictionary)["looker"] = int(co.marks.get("looker", player_id))
			## "You may look at cards exiled with ~."
			for pair in RulesEngine.RuleWords.standing(engine.state, "peek"):
				if str(pair[1]["peek"]) == "EXILED" and int(co.marks.get("exiled_with", 0)) == (pair[0] as GameObject).object_id:
					(c as Dictionary)["looker"] = (pair[0] as GameObject).controller_id
	return out


## "You may look at the top card of your library any time." / "Play with the top card of your library revealed." (Courser of Kruphix,
## Oracle of Mul Daya, Future Sight ...): the top card as a card dict while the player has such a permanent, else {}.
static func _revealed_top(engine: RulesEngine, player_id: int, cat: Object) -> Dictionary:
	## (also when its owner may play it from there: "You may play lands from the top of your library")
	if not _top_is_public(engine, player_id) and not _has_top_text(engine, player_id, "you may look at the top card of your library any time") \
			and engine.play_from_top_permissions(player_id).is_empty() \
			and not RulesEngine.RuleWords.standing(engine.state, "top_seen").any(func(p: Array) -> bool: return (p[0] as GameObject).controller_id == player_id) \
			and not KeywordRules.OwnCasts.ZoneCasts.any_for(engine, player_id, EngineEnums.ZoneId.LIBRARY):
		return {}
	var lib: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.LIBRARY, player_id)
	if lib == null or lib.object_ids.is_empty():
		return {}
	var top: GameObject = engine.state.objects.get(int(lib.object_ids[0]))
	return _card_dict(engine, top, cat) if top != null else {}


## Who else may look at the top card of that library now, with the card: {seat: card dict} (Xanathar).
static func _top_lent(engine: RulesEngine, player_id: int, cat: Object) -> Dictionary:
	var out := {}
	for seat in engine.state.players.size():
		for id in (engine.tops_lent(seat) if seat != player_id else []):
			var top: GameObject = engine.state.objects.get(int(id))
			if top != null and top.owner_id == player_id:
				out[seat] = _card_dict(engine, top, cat)
	return out


## "Play with the top card of your library revealed": everyone sees it.
static func _top_is_public(engine: RulesEngine, player_id: int) -> bool:
	return _has_top_text(engine, player_id, "play with the top card of your library revealed") or not RulesEngine.RuleWords.standing(engine.state, "top_shown").is_empty()


static func _has_top_text(engine: RulesEngine, player_id: int, fragment: String) -> bool:
	var bf: Zone = engine.state.zones.get_zone(EngineEnums.ZoneId.BATTLEFIELD)
	if bf == null:
		return false
	for oid in bf.object_ids:
		var o: GameObject = engine.state.objects.get(oid)
		if o != null and o.controller_id == player_id and o.definition is CardDefinition and engine.text_works(o) and (o.definition as CardDefinition).oracle_text.to_lower().contains(fragment):
			return true
	return false


## Legal attackers per player, worked out once per rebuild (the old code asked again for every card on the table).
static var _legal_cache: Dictionary = {}
static var _caching: bool = false


static func _legal_attackers(engine: RulesEngine, player_id: int) -> Array:
	if not _caching:
		return engine.legal_attacker_ids(player_id)
	if not _legal_cache.has(player_id):
		_legal_cache[player_id] = engine.legal_attacker_ids(player_id)
	return _legal_cache[player_id]
