extends Control

const BUILD := 57
const Mats := preload("res://engine/session/playmat_catalog.gd")
const AiBlocks := preload("res://engine/session/ai_blocks.gd")
const NameEffects := preload("res://engine/abilities/name_effects.gd")
const SuperPlaymatScript := preload("res://scripts/playmat/super_playmat.gd")
const LivingBattlefieldScript := preload("res://scripts/playmat/living_battlefield.gd")
const MAT_STYLES := ["battlefield", "aether", "painted"]
const MAT_STYLE_NAMES := {"battlefield": "Battlefield", "aether": "Aether", "painted": "Painted"}
## Which field node shows each animated style (the felt "__mat" covers "painted").
const MAT_NODES := {"battlefield": "__battle", "aether": "__live"}
## Developer logging and the F3 overlay: editor and debug builds only, never in a build handed to players.
var DEBUG_MATCH: bool = OS.is_debug_build()
const CardFaceScript := preload("res://scripts/card_face.gd")
const UiStyle := preload("res://scripts/ui/ui_style.gd")
const AudioIcon := preload("res://scripts/ui/audio_icon.gd")
const RIVAL_TEAL := Color(0.18, 0.42, 0.48)
const YOU_EMBER := Color(0.42, 0.18, 0.08)
const PANEL := Color(0.10, 0.11, 0.12, 0.94)
const GOLD := Color(0.93, 0.78, 0.28)
const INK := Color(0.93, 0.93, 0.90)
const MUTED := Color(0.72, 0.74, 0.70)
const HAND_CHIP := Vector2(80, 112)
const BOARD_CHIP := Vector2(48, 68)
const SIDE_W := 228
## The bottom-right corner is shared by the hand (left), the chat box (online) and the deck: each has its own space.
const CHAT_W := 388
const TURN_GREEN := Color(0.18, 0.78, 0.32)
## The match chrome: bronze header, green-black panels with brass rims (see the concept mock-up).
const BRONZE := Color(0.21, 0.14, 0.08)
const BRONZE_DARK := Color(0.12, 0.08, 0.05)
const BRASS := Color(0.62, 0.48, 0.20)
const PANEL_GREEN := Color(0.04, 0.075, 0.06)
## Gold border: a card you can play right now. Light blue border: the card you have selected.
const PLAYABLE_GOLD := Color(1.0, 0.84, 0.18)
const SELECT_BLUE := Color(0.62, 0.84, 1.0)
const COMMAND_CHIP := Vector2(72, 100)
const TRACK := [["upkeep", "Upkeep"], ["draw", "Draw"], ["main1", "Main 1"], ["combat", "Combat"], ["main2", "Main 2"], ["end", "End"]]
const TURN_RED := Color(0.86, 0.16, 0.14)
const ATTACK_RED := Color(0.92, 0.22, 0.16)
const BLOCK_BLUE := Color(0.30, 0.62, 0.98)

## Drawn until a guest receives the host's first view.
var _waiting_view: TableView = null
var session = null
var header_label: Label
var you_life: Label
var rival_life: Label
var rival_title_label: Label
var you_title_label: Label
var inspector_art: TextureRect
var inspector_title: Label
var inspector_type: Label
var inspector_text: Label
var log_label: Label
var audio_button: Button
var audio_panel: PanelContainer
var quit_dialog: ConfirmationDialog
var music
## Sound effects were removed (they cost frames); _tap_sfx stays as a no-op so the call sites don't change.
var sfx = null
var you_zones: Dictionary = {}
var rival_zones: Dictionary = {}
var hand_row: HBoxContainer
var pile_labels: Dictionary = {}
var menu_overlay: ColorRect
var mat_toggle_btn: Button
## Menu controls that only make sense against the bot: hidden in online matches (new game, import).
var menu_solo_nodes: Array = []
var turn_border: Panel
var hover_wrap: CenterContainer
var hover_art: TextureRect
var hover_name: Label
var hover_printed: Control
var you_library_btn: Button
var draw_btn: Button
var deck_btn: Button
var _deck_style: StyleBoxFlat
## Border styles of the cards you can play right now; pulsed every frame so they flash.
var _playable_styles: Array = []
## F3 shows the developer log over the board. Off by default.
var _show_debug := false
var _deck_flashing := false
var phase_chips: Dictionary = {}
var turn_owner_label: Label
var hint_label: Label
var next_turn_btn: Button
var history_panel: PanelContainer
var history_button: Button
var coin_overlay: ColorRect
var coin_face: Label
var coin_status: Label
var coin_call_row: HBoxContainer
var coin_continue: Button
var _coin_state := 0
var history_text: RichTextLabel
var _history_cards: Dictionary = {}
var _history_shown := 0
var declare_btn: Button
var _rival_target: PanelContainer
var _hint_hold := 0.0
var you_cmd_row: HBoxContainer
var rival_cmd_row: HBoxContainer
var play_btn: Button
var ability_box: VBoxContainer
var pass_btn: Button
var attack_btn: Button
var all_attack_btn: Button
var all_defend_btn: Button
var _flash_t := 0.0
var _was_tapped: Dictionary = {}
## Blocks you are lining up while the opponent attacks: attacker id -> Array of your creature ids.
var _pending_blocks: Dictionary = {}
## Your creature picked to block, waiting for you to click an attacker.
var _block_pick: String = ""
## Creatures you have clicked to attack with, while picking attackers.
var _pending_attackers: Array = []
## Attackers sent at a planeswalker or battle: {creature id: that card's id}. The others attack the rival.
var _attack_aims: Dictionary = {}
## PC controls: the card being looked at closely (docked side panel), your permanents with an ability you can use now (marked
## with ⚡), and the keyboard shortcut list (F1).
var _inspector: CardInspector = null
var _active_ids: Dictionary = {}
var _shortcut_help: Control = null
const ACTIVE_BLUE := Color(0.35, 0.78, 1.0)
const SHORTCUTS := [
	["Space", "Next step / pass priority"],
	["Enter", "End your turn"],
	["A", "Attack: start, or send the creatures you picked (also confirms blocks)"],
	["1 - 9", "Pick that option on an open choice screen"],
	["Esc", "Close the inspector, cancel a choice, or clear an Override"],
	["I", "Inspect the selected card"],
	["F1", "Show or hide this list"],
	["F8", "Report a bug"],
	["Right-click", "A card's menu: inspect it, cast it, use its abilities, choose it as a target"],
	["Double-click", "Send one of your creatures to attack"],
	["Click a planeswalker", "While attacking: the creatures you picked attack it instead of the rival"],
	["Drag", "A hand card onto your battlefield to play it; your creature onto the rival's side to attack"],
]
var dice_overlay: ColorRect
var _dice_busy: Dictionary = {}
var mulligan_overlay: ColorRect
var mulligan_hand_row: HBoxContainer
var mulligan_title: Label
var mulligan_sub: Label
var keep_btn: Button
var mulligan_btn: Button
var powder_btn: Button
var debug_label: Label
var draw_preview: Control
var draw_preview_host: CenterContainer
var _mulligan_sig := ""
var _mulligan_wait_shown := false
## Online guest: choosing attackers on this screen (the host only hears the final list).
var _guest_attack := false
var import_overlay: ImportOverlay
var you_cmdr_label: Label
var rival_cmdr_label: Label
var gameover_overlay: ColorRect
var gameover_title: Label
var gameover_sub: Label
var gameover_again: Button
var _gameover_shown := false
var _peer_left := false
var _net_banner: Label
var _big_note: Label
var _big_note_fade: Tween

func _ready() -> void:
	clip_contents = true
	theme = UiStyle.make_theme()  ## the match look (panels, pick screens, buttons, sliders, menus)
	set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	music = get_node_or_null("/root/Music")
	var sfx_node := get_node_or_null("/root/Sfx")
	if sfx_node != null:
		sfx_node.set_match_active(true)  ## tavern, cork and glasses play only during a match
	var cat := _catalog()
	if cat and cat.has_signal("art_updated") and not cat.art_updated.is_connected(_on_art_updated):
		cat.art_updated.connect(_on_art_updated)
	var net := get_node_or_null("/root/GameNet")
	if net and net.has_signal("view_received") and not net.view_received.is_connected(_refresh):
		net.view_received.connect(_refresh)
	add_to_group("aetherfold_table")
	session = GameSession.new()
	session.manual_draw = true
	session.coin_flip = true
	session.debug_enabled = DEBUG_MATCH
	_start_from_app_state()
	_build()
	import_overlay = ImportOverlay.new()
	add_child(import_overlay)
	import_overlay.play_imported.connect(_on_play_imported)
	_refresh()
	_set_status("Opening hand — Keep or Mulligan.")

func _catalog() -> Node:
	return get_node_or_null("/root/ScryfallCatalog")


## The other player's name (the bot plays the deck you picked for it, so it is named after that deck).
func _rival_name() -> String:
	var b = _board()
	var n := str(b.rival.get("name", "")).strip_edges() if b != null else ""
	return n if n != "" else "Your rival"


func _board():
	var app := get_node_or_null("/root/AppState")
	if app != null and app.is_mp_client():
		var net := get_node_or_null("/root/GameNet")
		if net != null and net.last_view != null:
			return net.last_view
	if session != null and session.view != null:
		return session.view
	if _waiting_view == null:
		_waiting_view = TableView.waiting()
	return _waiting_view


func _start_from_app_state() -> void:
	var app := get_node_or_null("/root/AppState")
	if session == null:
		session = GameSession.new()
		session.manual_draw = true
		session.coin_flip = true
		session.debug_enabled = DEBUG_MATCH
	if app != null:
		session.skip_ai = bool(app.skip_ai)
		session.you_seat = int(app.you_seat)
		if app.is_mp_client():
			return
		var demo = app.make_demo()
		session.start_with_demo(demo)
		return
	session.start_table_demo()


func _on_main_menu() -> void:
	if quit_dialog:
		quit_dialog.popup_centered()
		return
	_leave_to_menu()


func _leave_to_menu() -> void:
	var net := get_node_or_null("/root/GameNet")
	if net and net.has_method("leave"):
		net.leave()
	var app := get_node_or_null("/root/AppState")
	if app:
		app.reset_match_flags()
	get_tree().change_scene_to_file("res://scenes/main_menu.tscn")


## The seat of the guest whose action is being carried out: what goes wrong is said to them, whichever seat they play now.
var _for_guest: int = 1


## A guest's action, run here on the host (which owns the game). Turn actions run "as" the guest's seat, so the same
## code that plays your own turn plays theirs.
func apply_net_action(kind: String, payload: Dictionary, player_id: int) -> void:
	if session == null or session.engine == null:
		return
	if kind == "call_coin":
		if session.match_start == GameSession.MatchStart.COIN_FLIP and session.flip_caller == player_id:
			session.call_coin(bool(payload.get("heads", true)), player_id)
		_refresh()
		return
	## Only keeping or mulliganing is allowed until both players have kept their hands.
	if kind != "keep" and kind != "mulligan" and kind != "powder" and session.match_start != GameSession.MatchStart.MAIN_GAME:
		return
	if kind == "powder":
		session.use_powder(player_id)
		_refresh()
		return
	if kind == "keep":
		session.keep_hand(player_id)
		_refresh()
		return
	if kind == "put_back":
		session.put_back_for(player_id, int(payload.get("id", 0)))
		_refresh()
		return
	if kind == "mulligan":
		session.take_mulligan(player_id)
		_refresh()
		return
	## (the guest may control the host's player now, or be controlled: `player_id` is the seat they play)
	if not kind.begins_with("override"):
		var seat: int = session.seat_for(player_id)
		if session.engine.driver_of(seat) != player_id:
			var net := get_node_or_null("/root/GameNet")
			if net != null:
				net.send_notice(player_id, "%s controls you now and plays for you." % session.engine.state.players[session.engine.driver_of(seat)].name)
			_refresh()
			return
		_for_guest = player_id
		player_id = seat
	## Override menu: the guest asks (the host decides), or answers the host's question.
	if kind == "override":
		_on_guest_override(payload.get("op", {}), player_id)
		return
	if kind == "override_vote":
		_on_override_vote(int(payload.get("id", 0)), bool(payload.get("yes", false)))
		return
	if kind == "draw":
		if session.engine.state.draw_pending and session.engine.state.active_player_id == player_id:
			session.last_error = ""
			session.as_seat(player_id, func() -> void: session.ack_draw())
			_notice_if_failed()
		_refresh()
		return
	if kind == "answer":
		session.last_error = ""
		session.answer_prompt(player_id, str(payload.get("kind", "")), null if bool(payload.get("cancel", false)) else payload.get("value", null))
		_notice_if_failed()
		_refresh()
		return
	if kind == "defend_all":
		if session.blocks_seat == player_id:
			session.last_error = ""
			session.as_seat(player_id, func() -> void: session.declare_blocks(AiBlocks.plan(session.engine, player_id)))
			_notice_if_failed()
		_refresh()
		return
	if kind == "blocks":
		if session.blocks_seat == player_id:
			session.last_error = ""
			session.as_seat(player_id, func() -> void: session.declare_blocks(payload.get("blocks", {})))
			_notice_if_failed()
		_refresh()
		return
	if kind == "menu" or kind == "menu_pick":
		if int(session.engine.state.awaiting.get("player_id", -1)) != player_id:
			return
		session.last_error = ""
		var moid := int(payload.get("id", 0))
		session.as_seat(player_id, func() -> void: _net_card_menu(kind, moid, int(payload.get("index", -1)), player_id))
		_notice_if_failed()
		_refresh()
		return
	## Everything else needs priority: a guest can't act in the host's turn.
	if int(session.engine.state.awaiting.get("player_id", -1)) != player_id:
		return
	session.last_error = ""
	session.as_seat(player_id, func() -> void:
		match kind:
			"pass":
				session.pass_to_next_part()
			"end_turn":
				session.end_you_turn()
			"attack":
				session.attack_all()
			"attack_with":
				session.attack_with(payload.get("ids", []), payload.get("at", {}) if payload.get("at", {}) is Dictionary else {})
			"play":
				var oid := int(payload.get("id", 0))
				var zone := str(payload.get("zone", "hand"))
				session.settle_for(oid)
				if zone == "battlefield":
					session.activate_auto(oid)
				elif str(payload.get("kind", "")) == "land":
					session.play_land(oid)
				else:
					session.cast_auto(player_id, oid)
				session.last_error = session.plain_error(session.last_error, oid)
	)
	_notice_if_failed()
	_refresh()

func _set_status(text: String) -> void:
	if log_label:
		log_label.text = text
	## The side log is easy to miss, so the same message shows beside the phase bar for a few seconds.
	if hint_label and text != "":
		hint_label.text = text
		_hint_hold = 7.0

func _build() -> void:
	var bg := ColorRect.new()
	bg.color = Color(0.05, 0.06, 0.06)
	bg.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	bg.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(bg)

	var root := VBoxContainer.new()
	root.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	root.add_theme_constant_override("separation", 0)
	root.clip_contents = true
	add_child(root)

	root.add_child(_build_header())
	root.add_child(_build_phase_track())

	var body := HBoxContainer.new()
	body.size_flags_vertical = SIZE_EXPAND_FILL
	body.clip_contents = true
	body.add_theme_constant_override("separation", 0)
	root.add_child(body)

	var board := VBoxContainer.new()
	board.size_flags_horizontal = SIZE_EXPAND_FILL
	board.size_flags_vertical = SIZE_EXPAND_FILL
	board.clip_contents = true
	board.add_theme_constant_override("separation", 2)
	body.add_child(board)

	rival_zones = _make_field(board, RIVAL_TEAL, ["Lands", "Non-creature permanents", "Creatures"], true)
	you_zones = _make_field(board, YOU_EMBER, ["Creatures", "Non-creature permanents", "Lands"])
	_wire_drop_zones(you_zones, "you")
	_wire_drop_zones(rival_zones, "rival")
	var build_lab := Label.new()
	build_lab.text = "BF-%d" % BUILD
	build_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	build_lab.add_theme_color_override("font_color", GOLD)
	build_lab.add_theme_font_size_override("font_size", 18)
	build_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
	board.add_child(build_lab)
	board.add_child(_build_hand())
	body.add_child(_build_sidebar())
	_build_turn_border()
	_build_hover()
	_build_deck_pile()
	_build_chat()
	_build_history_panel()
	_build_dice_tray()
	_build_menu()
	_build_gameover()
	_build_quit_confirm()
	_build_bug_report_dialog()
	_build_draw_preview()
	_build_mulligan_overlay()
	_build_coin_overlay()
	_build_debug_label()
	_paint_turn_border()

func _build_header() -> Control:
	## A bronze bar (darker at the bottom) with a brass line under it. Left: the turn; middle: the turn actions;
	## right: history / audio / dice, then the menus. Thin brass dividers keep the groups apart.
	var holder := VBoxContainer.new()
	holder.add_theme_constant_override("separation", 0)
	var bar := PanelContainer.new()
	var grad := Gradient.new()
	grad.set_color(0, Color(0.20, 0.13, 0.08))
	grad.set_color(1, Color(0.09, 0.06, 0.04))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	gtex.width = 4
	gtex.height = 64
	var style := StyleBoxTexture.new()
	style.texture = gtex
	style.content_margin_left = 16
	style.content_margin_right = 12
	style.content_margin_top = 7
	style.content_margin_bottom = 7
	bar.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 8)
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	header_label = Label.new()
	header_label.size_flags_horizontal = SIZE_EXPAND_FILL
	## Clipped so a long header ("... · GAME OVER") can never make the row wider than the window and push the sidebar off-screen.
	header_label.custom_minimum_size = Vector2(0, 0)
	header_label.clip_text = true
	header_label.text_overrun_behavior = TextServer.OVERRUN_TRIM_ELLIPSIS
	header_label.add_theme_font_size_override("font_size", 19)
	header_label.add_theme_color_override("font_color", Color(0.98, 0.93, 0.78))
	header_label.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.7))
	header_label.add_theme_constant_override("outline_size", 4)
	row.add_child(header_label)
	## Turn actions
	pass_btn = _header_button("Next phase ▶", Color(0.20, 0.45, 0.20), Color(0.95, 1.0, 0.92), _on_next_phase, 150)
	pass_btn.tooltip_text = "Move to the next part of the turn: Upkeep, Draw, Main 1, Combat, Main 2, End."
	row.add_child(pass_btn)
	attack_btn = _header_button("Attack", Color(0.58, 0.16, 0.12), Color(0.98, 0.94, 0.88), _on_attack, 100)
	attack_btn.tooltip_text = "Attack: double-click the creatures to send, then press this (or right-click one and choose Attack). Space passes priority. Enter ends the turn."
	row.add_child(attack_btn)
	all_attack_btn = _header_button("All attack", Color(0.45, 0.13, 0.10), Color(0.98, 0.94, 0.88), _on_all_attack, 96)
	all_attack_btn.tooltip_text = "Send every creature that can attack, in one click."
	row.add_child(all_attack_btn)
	all_defend_btn = _header_button("All defend", Color(0.15, 0.30, 0.45), Color(0.92, 0.96, 1.0), _on_all_defend, 96)
	all_defend_btn.tooltip_text = "Block as well as you can: good blocks first, gang blocks on big attackers, chump blocks only to stay alive."
	row.add_child(all_defend_btn)
	next_turn_btn = _header_button("End turn", BRONZE, INK, _on_end_turn, 104)
	next_turn_btn.tooltip_text = "Skip the rest of your turn. The rival plays, then it is your turn again."
	row.add_child(next_turn_btn)
	row.add_child(_header_divider())
	## Table tools
	history_button = _header_button("Hide history", BRONZE, INK, _toggle_history, 116)
	row.add_child(history_button)
	audio_button = _header_button("Audio", BRONZE, INK, _toggle_audio, 80)
	audio_button.tooltip_text = "Master, music and effects volume"
	row.add_child(audio_button)
	row.add_child(_header_button("Dice", BRONZE, INK, _on_dice, 72))
	var override_header := _header_button("Override", BRONZE, INK, _on_override, 88)
	override_header.tooltip_text = "Table fixes: add mana, change life, draw, kill, revive, exile, make tokens, +1/+1 ... Against the bot it happens at once; online the other player must agree."
	row.add_child(override_header)
	var bug_header := _header_button("Bug", BRONZE, INK, _on_report_bug, 56)
	bug_header.tooltip_text = "Report a bug (F8): saves the last 3 turns of this match and what you tell it."
	row.add_child(bug_header)
	row.add_child(_header_divider())
	## Menus
	row.add_child(_header_button("Menu", BRONZE, INK, _on_menu, 76))
	row.add_child(_header_button("Main menu", BRONZE, INK, _on_main_menu, 106))
	row.add_child(_header_divider())
	var build := Label.new()
	build.text = "BF-%d" % BUILD
	build.add_theme_font_size_override("font_size", 12)
	build.add_theme_color_override("font_color", Color(0.65, 0.55, 0.38))
	row.add_child(build)
	bar.add_child(row)
	holder.add_child(bar)
	var line := ColorRect.new()
	line.color = BRASS
	line.custom_minimum_size = Vector2(0, 2)
	holder.add_child(line)
	return holder


func _header_divider() -> Control:
	var d := ColorRect.new()
	d.color = Color(0.62, 0.48, 0.20, 0.55)
	d.custom_minimum_size = Vector2(2, 24)
	d.size_flags_vertical = SIZE_SHRINK_CENTER
	return d


func _header_button(text: String, bg: Color, fg: Color, cb: Callable, width: float = 120) -> Button:
	var b := Button.new()
	b.text = text
	b.custom_minimum_size = Vector2(width, 34)
	var n := StyleBoxFlat.new()
	n.bg_color = bg
	n.set_corner_radius_all(5)
	n.set_border_width_all(1)
	n.border_color = BRASS
	n.content_margin_left = 10
	n.content_margin_right = 10
	b.add_theme_stylebox_override("normal", n)
	var hv := n.duplicate() as StyleBoxFlat
	hv.bg_color = bg.lightened(0.12)
	hv.border_color = GOLD
	b.add_theme_stylebox_override("hover", hv)
	b.add_theme_color_override("font_color", fg)
	b.pressed.connect(cb)
	return b

func _make_field(parent: Control, tint: Color, zone_order: Array, rival_side: bool = false) -> Dictionary:
	var field := PanelContainer.new()
	field.size_flags_vertical = SIZE_EXPAND_FILL
	field.clip_contents = false
	var style := StyleBoxFlat.new()
	style.bg_color = tint.darkened(0.45)
	style.border_color = tint.lightened(0.15)
	style.set_border_width_all(2)
	field.add_theme_stylebox_override("panel", style)
	## Felt playmat behind the zones; the picture is chosen from the commander's colors in _apply_mats.
	var mat := TextureRect.new()
	mat.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	mat.stretch_mode = TextureRect.STRETCH_SCALE  ## whole mat visible, every color of it
	mat.mouse_filter = Control.MOUSE_FILTER_IGNORE
	mat.modulate = Color(0.92, 0.92, 0.92)
	field.add_child(mat)
	## Animated mat (scripts/playmat): same spot as the felt, one is shown at a time (Menu ▸ Playmat).
	## The rival's is flipped so its effects face them; both glow along the center line between the fields.
	var live: SuperPlaymatScript = SuperPlaymatScript.new()
	live.flip = rival_side
	live.seam_glow = 0.5
	live.sigil_amount = 0.2
	live.brightness = 0.82  ## a touch dimmer than the demo so cards and zone labels stay easy to read
	field.add_child(live)
	## Living Battlefield: the painted mat for the identity, brought to life (water, lava, leaves, weather,
	## particles). The rival's is turned 180° so each player sees the arena from their own side.
	var battle: LivingBattlefieldScript = LivingBattlefieldScript.new()
	battle.orient = 2 if rival_side else 0
	battle.fit = 1.0        ## crop to the field instead of stretching, so the painting keeps its proportions
	battle.brightness = 0.85
	field.add_child(battle)
	var zones_col := VBoxContainer.new()
	zones_col.clip_contents = true
	var map := {}
	for zone_name in zone_order:
		var zone := HBoxContainer.new()
		zone.size_flags_vertical = SIZE_EXPAND_FILL
		zone.clip_contents = false
		zone.custom_minimum_size = Vector2(0, BOARD_CHIP.y + 16)
		var lab := Label.new()
		lab.text = str(zone_name)
		lab.custom_minimum_size = Vector2(78, 0)
		lab.add_theme_color_override("font_color", Color(1, 1, 1, 0.55))
		lab.add_theme_font_size_override("font_size", 11)
		var scroll := ScrollContainer.new()
		scroll.size_flags_horizontal = SIZE_EXPAND_FILL
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.clip_contents = false
		scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_SHOW_NEVER
		var cards := HBoxContainer.new()
		cards.custom_minimum_size = Vector2(0, BOARD_CHIP.y + 8)
		cards.add_theme_constant_override("separation", 5)
		scroll.add_child(cards)
		zone.add_child(scroll)
		zones_col.add_child(zone)
		map[str(zone_name)] = cards
	field.add_child(zones_col)
	parent.add_child(field)
	map["__field"] = field
	map["__mat"] = mat
	map["__live"] = live
	map["__battle"] = battle
	_show_mat_mode(map)
	return map

func _build_hand() -> Control:
	var hand_wrap := PanelContainer.new()
	hand_wrap.size_flags_vertical = SIZE_FILL
	hand_wrap.custom_minimum_size = Vector2(0, 140)
	var hand_style := StyleBoxFlat.new()
	hand_style.bg_color = Color(0.04, 0.08, 0.05)
	hand_style.content_margin_left = 8
	## Leave the bottom-right to the deck (and the chat box in an online match) so no card slides underneath them;
	## a big hand scrolls inside what is left.
	var app_h := get_node_or_null("/root/AppState")
	var reserve := 106.0 + 24.0
	if app_h != null and app_h.is_mp():
		reserve += CHAT_W + 12.0
	hand_style.content_margin_right = 8.0 + reserve
	hand_style.content_margin_top = 4
	hand_style.content_margin_bottom = 6
	hand_wrap.add_theme_stylebox_override("panel", hand_style)
	var hand_inner := VBoxContainer.new()
	hand_inner.add_theme_constant_override("separation", 2)
	var hand_label := Label.new()
	hand_label.text = "Hand — a gold border means you can play that card now"
	hand_label.add_theme_color_override("font_color", MUTED)
	hand_label.add_theme_font_size_override("font_size", 12)
	hand_inner.add_child(hand_label)
	var hand_scroll := ScrollContainer.new()
	hand_scroll.size_flags_horizontal = SIZE_EXPAND_FILL
	hand_scroll.custom_minimum_size = Vector2(0, 114)
	hand_scroll.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	hand_scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	hand_scroll.clip_contents = true
	hand_row = HBoxContainer.new()
	hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	hand_row.add_theme_constant_override("separation", 6)
	hand_scroll.add_child(hand_row)
	hand_inner.add_child(hand_scroll)
	hand_wrap.add_child(hand_inner)
	return hand_wrap

func _build_sidebar() -> Control:
	var side := PanelContainer.new()
	side.custom_minimum_size = Vector2(SIDE_W, 0)
	side.size_flags_horizontal = SIZE_SHRINK_END
	side.size_flags_vertical = SIZE_EXPAND_FILL
	side.clip_contents = true
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_GREEN
	style.border_width_left = 2
	style.border_color = BRASS
	style.content_margin_left = 8
	style.content_margin_right = 8
	style.content_margin_top = 8
	style.content_margin_bottom = 8
	side.add_theme_stylebox_override("panel", style)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	col.size_flags_vertical = SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 6)

	var life_row := HBoxContainer.new()
	life_row.add_theme_constant_override("separation", 8)
	life_row.add_child(_life_block("You", "", true))
	life_row.add_child(_life_block("Rival", "", false))
	col.add_child(life_row)
	col.add_child(_pile_table())
	col.add_child(_build_command_panel())
	col.add_child(_build_inspector())

	ability_box = VBoxContainer.new()
	ability_box.add_theme_constant_override("separation", 4)
	ability_box.size_flags_horizontal = SIZE_EXPAND_FILL
	col.add_child(ability_box)

	play_btn = Button.new()
	play_btn.text = "Play selected"
	play_btn.custom_minimum_size = Vector2(0, 34)
	play_btn.pressed.connect(_on_activate)
	col.add_child(play_btn)
	declare_btn = Button.new()
	declare_btn.text = "Attack with this"
	declare_btn.custom_minimum_size = Vector2(0, 34)
	declare_btn.visible = false
	declare_btn.pressed.connect(_on_declare_attack)
	col.add_child(declare_btn)

	log_label = Label.new()
	log_label.add_theme_color_override("font_color", GOLD)
	log_label.add_theme_font_size_override("font_size", 12)
	log_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	log_label.max_lines_visible = 5
	log_label.size_flags_vertical = SIZE_EXPAND_FILL
	log_label.text = "What happened"
	col.add_child(log_label)

	side.add_child(col)
	return side

func _life_block(who: String, subtitle: String, is_you: bool) -> Control:
	var box := VBoxContainer.new()
	box.size_flags_horizontal = SIZE_EXPAND_FILL
	box.add_theme_constant_override("separation", 0)
	var who_lab := Label.new()
	who_lab.text = who
	who_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	who_lab.add_theme_font_size_override("font_size", 11)
	who_lab.add_theme_color_override("font_color", MUTED)
	box.add_child(who_lab)
	var life := Label.new()
	life.text = "40"
	life.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	life.add_theme_font_size_override("font_size", 26)
	life.add_theme_color_override("font_color", GOLD)
	if is_you:
		you_life = life
	else:
		rival_life = life
	box.add_child(life)
	var title_label := Label.new()
	title_label.text = subtitle
	title_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title_label.add_theme_font_size_override("font_size", 11)
	title_label.clip_text = true
	if not is_you:
		rival_title_label = title_label
	else:
		you_title_label = title_label
	box.add_child(title_label)
	## Commander damage taken from the opposing commander; 21 from one commander loses the game.
	var cmdr := Label.new()
	cmdr.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	cmdr.add_theme_font_size_override("font_size", 11)
	cmdr.clip_text = true
	cmdr.mouse_filter = Control.MOUSE_FILTER_PASS
	cmdr.tooltip_text = "Commander damage taken. 21 combat damage from a single commander loses the game."
	cmdr.visible = false
	box.add_child(cmdr)
	if is_you:
		you_cmdr_label = cmdr
	else:
		rival_cmdr_label = cmdr
	if is_you:
		var mine := PanelContainer.new()
		mine.size_flags_horizontal = SIZE_EXPAND_FILL
		var gs := StyleBoxFlat.new()
		gs.bg_color = Color(0.02, 0.07, 0.03)
		gs.border_color = Color(0.30, 0.72, 0.34)
		gs.set_border_width_all(3)
		gs.set_corner_radius_all(10)
		gs.set_content_margin_all(3)
		gs.shadow_color = Color(0, 0, 0, 0.55)
		gs.shadow_size = 7
		gs.shadow_offset = Vector2(0, 3)
		mine.add_theme_stylebox_override("panel", gs)
		mine.add_child(_life_face(box, Color(0.25, 0.65, 0.30)))
		return mine
	## The rival's life box is also the target of your attack: click it to send your attackers.
	_rival_target = PanelContainer.new()
	_rival_target.size_flags_horizontal = SIZE_EXPAND_FILL
	_rival_target.mouse_filter = Control.MOUSE_FILTER_STOP
	_rival_target.tooltip_text = "While you are attacking, click here to send your attackers at the rival."
	_rival_target.add_theme_stylebox_override("panel", _target_style(0.0, false))
	_rival_target.gui_input.connect(_on_rival_target_input)
	_rival_target.add_child(_life_face(box, Color(0.78, 0.20, 0.15)))
	return _rival_target


func _target_style(pulse: float, active: bool) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	## The rival's box is always framed in red (yours is green); it flares while you pick attackers.
	st.bg_color = Color(0.5, 0.08, 0.06, 0.25 + 0.2 * pulse) if active else Color(0.20, 0.05, 0.04, 0.75)
	st.border_color = ATTACK_RED.lerp(Color(1, 1, 1), pulse * 0.6) if active else Color(0.72, 0.18, 0.14)
	st.set_border_width_all(4 if active else 3)
	st.set_corner_radius_all(10)
	st.set_content_margin_all(3)
	st.shadow_color = Color(0, 0, 0, 0.55)
	st.shadow_size = 7
	st.shadow_offset = Vector2(0, 3)
	return st


func _on_rival_target_input(ev: InputEvent) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
		_on_rival_target_click()


## Attack mode: a click on a planeswalker or battle you can attack sends the creatures you picked at it (the ones not sent anywhere else
## yet); a second click takes them back. The attack itself starts with the Attack button or a click on the rival.
func _on_aim_click(thing_id: String) -> void:
	var card: Dictionary = _board().find_card(thing_id)
	var nm := str(card.get("name", "That card"))
	var free_ones: Array = _pending_attackers.filter(func(c: Variant) -> bool: return not _attack_aims.has(str(c)))
	if not free_ones.is_empty():
		for cid in free_ones:
			_attack_aims[str(cid)] = thing_id
		_set_status("%d creature%s will attack %s. Pick more, or press Attack." % [free_ones.size(), "" if free_ones.size() == 1 else "s", nm])
	elif _pending_attackers.any(func(c: Variant) -> bool: return str(_attack_aims.get(str(c), "")) == thing_id):
		for cid in _pending_attackers:
			if str(_attack_aims.get(str(cid), "")) == thing_id:
				_attack_aims.erase(str(cid))
		_set_status("They attack the rival instead of %s." % nm)
	else:
		_set_status("Double-click your creatures to pick them first, then click %s to attack it." % nm)
	_refresh()


func _can_aim_at(card_id: String) -> bool:
	var v = _board()
	return _in_attack_mode() and v != null and (v.attackable as Array).has(card_id)


## Attack target: the rival, for every creature that wasn't sent at a planeswalker or battle (CR 508.1b).
func _on_rival_target_click() -> void:
	if not _in_attack_mode():
		_set_status("Pick a creature and press Attack with this first.")
		return
	if _pending_attackers.is_empty():
		_set_status("Click one of your creatures first, then click the rival to attack.")
		return
	_confirm_attack()


## Sidebar button: attack with the selected creature.
func _on_declare_attack() -> void:
	if session == null or session.view == null:
		return
	var sid := str(session.selected_id)
	if sid == "":
		return
	if not _in_attack_mode():
		_pending_attackers.clear()
		if _is_guest():
			_guest_attack = true
		else:
			if not session.can_play():
				_set_status("Keep or Mulligan first.")
				return
			var r: SubmitResult = session.begin_attack()
			if not r.ok:
				_refresh()
				_set_status(r.error)
				return
	if not _pending_attackers.has(sid):
		_on_attack_click(sid)
	else:
		_refresh()
	if _in_attack_mode() and not _pending_attackers.is_empty():
		_set_status("Now click the rival (top right) to attack%s. Click more creatures first to send them too." % _aim_hint())


func _chip_style(bg: Color, border: Color) -> StyleBoxFlat:
	var st := StyleBoxFlat.new()
	st.bg_color = bg
	st.border_color = border
	st.set_border_width_all(2)
	st.set_corner_radius_all(12)
	st.content_margin_left = 8
	st.content_margin_right = 8
	return st

## The turn at a glance: Upkeep, Draw, Main 1, Combat, Main 2, End. Draw, Combat and End are buttons.
func _build_phase_track() -> Control:
	var bar := PanelContainer.new()
	var style := StyleBoxFlat.new()
	style.bg_color = PANEL_GREEN
	style.content_margin_left = 14
	style.content_margin_right = 10
	style.content_margin_top = 4
	style.content_margin_bottom = 4
	bar.add_theme_stylebox_override("panel", style)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 6)
	turn_owner_label = Label.new()
	turn_owner_label.custom_minimum_size = Vector2(130, 0)
	turn_owner_label.add_theme_font_size_override("font_size", 15)
	row.add_child(turn_owner_label)
	for entry in TRACK:
		var key: String = entry[0]
		var chip := Button.new()
		chip.text = entry[1]
		chip.custom_minimum_size = Vector2(98, 28)
		chip.focus_mode = Control.FOCUS_NONE
		if key == "draw":
			chip.pressed.connect(_on_click_library)
			chip.tooltip_text = "Click your deck to draw your card for the turn."
		elif key == "combat":
			chip.pressed.connect(_on_attack)
			chip.tooltip_text = "Go to combat, then click each creature you want to attack with."
		elif key == "end":
			chip.pressed.connect(_on_end_turn)
			chip.tooltip_text = "End your turn."
		elif key == "main1" or key == "main2":
			chip.pressed.connect(_on_main_chip.bind(key))
			chip.tooltip_text = "Go to this main phase, where you play lands, creatures and sorceries."
		row.add_child(chip)
		phase_chips[key] = chip
	hint_label = Label.new()
	hint_label.size_flags_horizontal = SIZE_EXPAND_FILL
	hint_label.clip_text = true
	hint_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	hint_label.add_theme_font_size_override("font_size", 15)
	hint_label.add_theme_color_override("font_color", GOLD)
	row.add_child(hint_label)
	bar.add_child(row)
	return bar

func _paint_phase_track() -> void:
	if turn_owner_label == null or session == null or session.view == null:
		return
	var v = session.view
	var mine: bool = bool(v.active_is_you)
	turn_owner_label.text = "YOUR TURN" if mine else "RIVAL'S TURN"
	turn_owner_label.add_theme_color_override("font_color", TURN_GREEN if mine else TURN_RED)
	for key in phase_chips.keys():
		var chip: Button = phase_chips[key]
		var now: bool = str(v.turn_track) == str(key)
		var bg := Color(0.07, 0.16, 0.09)
		var fg := Color(0.80, 0.86, 0.76)
		var border := Color(0.36, 0.30, 0.14)
		if now:
			bg = TURN_GREEN.darkened(0.15) if mine else TURN_RED.darkened(0.2)
			fg = Color(0.04, 0.1, 0.04) if mine else Color(1, 0.94, 0.9)
			border = GOLD
		for sname in ["normal", "hover", "pressed", "disabled", "focus"]:
			chip.add_theme_stylebox_override(sname, _chip_style(bg, border))
		for cname in ["font_color", "font_hover_color", "font_pressed_color", "font_disabled_color"]:
			chip.add_theme_color_override(cname, fg)

## What to do next, in plain words, beside the phase bar.
func _paint_hint() -> void:
	if hint_label == null or session == null or session.view == null:
		return
	var v = session.view
	var t := ""
	if not session.can_play():
		t = "Keep or Mulligan your hand."
	elif not bool(v.active_is_you):
		t = "Rival is taking their turn…"
	elif session.draw_waiting():
		t = "Click your deck to draw a card."
	else:
		match str(v.turn_track):
			"main1", "main2":
				t = "Play a land or spell (gold border = playable). Then Combat or Next turn."
			"combat":
				t = "Click creatures to attack with."
			_:
				t = "Press Pass to move on, or Next turn to end your turn."
	hint_label.text = t

## Both commanders, where you can see them. Click yours to cast it (the Gold border means you can).
func _build_command_panel() -> Control:
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = PANEL
	st.set_corner_radius_all(6)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var title := Label.new()
	title.text = "Command zone"
	title.add_theme_font_size_override("font_size", 12)
	title.add_theme_color_override("font_color", MUTED)
	col.add_child(title)
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	var you_col := VBoxContainer.new()
	you_col.add_theme_constant_override("separation", 2)
	you_col.add_child(_mini("You", GOLD))
	you_cmd_row = HBoxContainer.new()
	you_col.add_child(you_cmd_row)
	var rival_col := VBoxContainer.new()
	rival_col.add_theme_constant_override("separation", 2)
	rival_col.add_child(_mini("Rival", GOLD))
	rival_cmd_row = HBoxContainer.new()
	rival_col.add_child(rival_cmd_row)
	row.add_child(you_col)
	row.add_child(rival_col)
	col.add_child(row)
	box.add_child(col)
	return box

func _fill_command(container: HBoxContainer, cards: Array, mine: bool) -> void:
	_clear(container)
	if cards.is_empty():
		var none := Label.new()
		none.text = "on the table"
		none.add_theme_font_size_override("font_size", 11)
		none.add_theme_color_override("font_color", MUTED)
		none.custom_minimum_size = Vector2(COMMAND_CHIP.x, 20)
		container.add_child(none)
		return
	for card in cards:
		var slot := VBoxContainer.new()
		slot.add_theme_constant_override("separation", 1)
		slot.add_child(_card_chip(card, false, mine, COMMAND_CHIP))
		var note := Label.new()
		note.add_theme_font_size_override("font_size", 11)
		note.add_theme_color_override("font_color", PLAYABLE_GOLD if bool(card.get("playable", false)) else MUTED)
		var tax := int(card.get("commander_tax", 0))
		if bool(card.get("companion", false)):
			note.text = "Companion: {3}, click" if mine and bool(card.get("playable", false)) else "Companion"
		elif bool(card.get("emblem", false)):
			note.text = "Emblem: click to use" if mine and bool(card.get("playable", false)) else "Emblem"
		elif mine:
			note.text = "Click to cast" if bool(card.get("playable", false)) else ("Tax +%d" % tax if tax > 0 else "Not castable yet")
		else:
			note.text = "Tax +%d" % tax if tax > 0 else "Commander"
		slot.add_child(note)
		container.add_child(slot)

func _pile_table() -> Control:
	var box := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = PANEL
	st.set_corner_radius_all(6)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	box.add_theme_stylebox_override("panel", st)
	var grid := GridContainer.new()
	grid.columns = 3
	grid.add_theme_constant_override("h_separation", 8)
	grid.add_theme_constant_override("v_separation", 3)
	grid.add_child(_mini("", MUTED))
	grid.add_child(_mini("You", GOLD))
	grid.add_child(_mini("Rival", GOLD))
	for pile in ["Hand", "Library", "GY", "Exile", "Command"]:
		var key: String = "graveyard" if pile == "GY" else pile.to_lower()
		grid.add_child(_mini(pile, MUTED))
		var rival_v: Control = _mini("0", INK)
		if key == "hand":
			var hb := Button.new()
			hb.text = "0"
			hb.disabled = true
			hb.custom_minimum_size = Vector2(52, 22)
			hb.add_theme_font_size_override("font_size", 12)
			hb.pressed.connect(_on_view_pile.bind(EngineEnums.ZoneId.HAND, false))
			rival_v = hb
		if key == "graveyard" or key == "exile":
			var rb := Button.new()
			rb.text = "0"
			rb.custom_minimum_size = Vector2(52, 22)
			rb.add_theme_font_size_override("font_size", 12)
			rb.tooltip_text = "Look at the rival's %s" % ("graveyard" if key == "graveyard" else "exile")
			rb.pressed.connect(_on_view_pile.bind(EngineEnums.ZoneId.GRAVEYARD if key == "graveyard" else EngineEnums.ZoneId.EXILE, false))
			rival_v = rb
		if key == "library":
			you_library_btn = Button.new()
			you_library_btn.text = "0"
			you_library_btn.custom_minimum_size = Vector2(52, 22)
			you_library_btn.add_theme_font_size_override("font_size", 12)
			you_library_btn.pressed.connect(_on_click_library)
			grid.add_child(you_library_btn)
			pile_labels["you_library"] = you_library_btn
		elif key == "command":
			var you_cmd := Button.new()
			you_cmd.text = "—"
			you_cmd.custom_minimum_size = Vector2(52, 22)
			you_cmd.add_theme_font_size_override("font_size", 12)
			you_cmd.pressed.connect(_on_click_command)
			grid.add_child(you_cmd)
			pile_labels["you_command"] = you_cmd
		elif key == "graveyard" or key == "exile":
			var pile_btn := Button.new()
			pile_btn.text = "0"
			pile_btn.custom_minimum_size = Vector2(52, 22)
			pile_btn.add_theme_font_size_override("font_size", 12)
			pile_btn.tooltip_text = "Look at your %s (and cast from it: flashback, escape, cards exiled with \"you may play it\")" % ("graveyard" if key == "graveyard" else "exile")
			var zid: int = EngineEnums.ZoneId.GRAVEYARD if key == "graveyard" else EngineEnums.ZoneId.EXILE
			pile_btn.pressed.connect(_on_view_pile.bind(zid, true))
			grid.add_child(pile_btn)
			pile_labels["you_%s" % key] = pile_btn
		else:
			var you_v := _mini("0", INK)
			grid.add_child(you_v)
			pile_labels["you_%s" % key] = you_v
		grid.add_child(rival_v)
		pile_labels["rival_%s" % key] = rival_v
	box.add_child(grid)
	return box

func _mini(text: String, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_color_override("font_color", color)
	l.add_theme_font_size_override("font_size", 12)
	l.custom_minimum_size = Vector2(52, 16)
	l.clip_text = true
	l.autowrap_mode = TextServer.AUTOWRAP_OFF
	return l

func _build_inspector() -> Control:
	var wrap := HBoxContainer.new()
	wrap.add_theme_constant_override("separation", 8)
	wrap.custom_minimum_size = Vector2(0, 118)
	inspector_art = TextureRect.new()
	inspector_art.custom_minimum_size = Vector2(78, 110)
	inspector_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	inspector_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	wrap.add_child(inspector_art)
	var texts := VBoxContainer.new()
	texts.size_flags_horizontal = SIZE_EXPAND_FILL
	inspector_title = Label.new()
	inspector_title.add_theme_font_size_override("font_size", 14)
	inspector_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector_title.max_lines_visible = 2
	texts.add_child(inspector_title)
	inspector_type = Label.new()
	inspector_type.add_theme_color_override("font_color", MUTED)
	inspector_type.add_theme_font_size_override("font_size", 11)
	inspector_type.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector_type.max_lines_visible = 2
	texts.add_child(inspector_type)
	inspector_text = Label.new()
	inspector_text.add_theme_font_size_override("font_size", 11)
	inspector_text.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	inspector_text.max_lines_visible = 4
	inspector_text.size_flags_vertical = SIZE_EXPAND_FILL
	texts.add_child(inspector_text)
	wrap.add_child(texts)
	return wrap

func _build_menu() -> void:
	menu_overlay = ColorRect.new()
	menu_overlay.color = Color(0.02, 0.03, 0.03, 0.78)
	menu_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	menu_overlay.visible = false
	menu_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	menu_overlay.add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.set_corner_radius_all(12)
	st.set_border_width_all(2)
	st.border_color = GOLD.darkened(0.2)
	st.content_margin_left = 24
	st.content_margin_right = 24
	st.content_margin_top = 18
	st.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 8)
	var title := Label.new()
	title.text = "Menu"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	var actions := HBoxContainer.new()
	actions.alignment = BoxContainer.ALIGNMENT_CENTER
	actions.add_theme_constant_override("separation", 12)
	var restart := Button.new()
	restart.text = "New game"
	restart.custom_minimum_size = Vector2(120, 32)
	restart.pressed.connect(_on_new_game)
	var import_b := Button.new()
	import_b.text = "Import Deck"
	import_b.custom_minimum_size = Vector2(140, 32)
	import_b.pressed.connect(_on_open_import)
	var bug_b := Button.new()
	bug_b.text = "Report bug"
	bug_b.custom_minimum_size = Vector2(130, 32)
	bug_b.pressed.connect(func() -> void:
		_hide_menu()
		_on_report_bug())
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(120, 32)
	close.pressed.connect(_hide_menu)
	actions.add_child(restart)
	menu_solo_nodes.append(restart)
	actions.add_child(import_b)
	menu_solo_nodes.append(import_b)
	actions.add_child(bug_b)
	actions.add_child(close)
	col.add_child(actions)
	## Look of the table, kept in the player profile. Works in online matches too (it only changes your screen).
	var looks := HBoxContainer.new()
	looks.alignment = BoxContainer.ALIGNMENT_CENTER
	mat_toggle_btn = Button.new()
	mat_toggle_btn.custom_minimum_size = Vector2(200, 32)
	mat_toggle_btn.tooltip_text = "Click to switch:\nBattlefield: the painted mat for your commander's colors, brought to life.\nAether: flowing swirls in your colors.\nPainted: the same painting, still."
	mat_toggle_btn.pressed.connect(_on_toggle_mats)
	looks.add_child(mat_toggle_btn)
	col.add_child(looks)
	_paint_mat_toggle()
	panel.add_child(col)
	center.add_child(panel)
	add_child(menu_overlay)

## Victory / defeat banner shown when the game ends. It sits over the whole table (dimmed, still visible behind),
## so the result and the way out are always on screen.
func _build_gameover() -> void:
	gameover_overlay = ColorRect.new()
	gameover_overlay.color = Color(0.01, 0.01, 0.03, 0.72)
	gameover_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	gameover_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	gameover_overlay.z_index = 40
	gameover_overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	gameover_overlay.add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.set_corner_radius_all(16)
	st.set_border_width_all(3)
	st.border_color = GOLD
	st.shadow_color = Color(0.6, 0.45, 1.0, 0.35)
	st.shadow_size = 24
	st.content_margin_left = 48
	st.content_margin_right = 48
	st.content_margin_top = 30
	st.content_margin_bottom = 30
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	gameover_title = Label.new()
	gameover_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameover_title.add_theme_font_size_override("font_size", 52)
	col.add_child(gameover_title)
	gameover_sub = Label.new()
	gameover_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	gameover_sub.add_theme_font_size_override("font_size", 18)
	gameover_sub.add_theme_color_override("font_color", INK)
	gameover_sub.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	gameover_sub.custom_minimum_size = Vector2(440, 0)
	col.add_child(gameover_sub)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 12)
	gameover_again = _header_button("Play again", GOLD.darkened(0.15), Color(0.12, 0.10, 0.04), _on_play_again, 150)
	row.add_child(gameover_again)
	row.add_child(_header_button("View board", Color(0.16, 0.17, 0.18), INK, _on_view_board, 130))
	row.add_child(_header_button("Main menu", Color(0.16, 0.17, 0.18), INK, _leave_to_menu, 130))
	col.add_child(row)
	panel.add_child(col)
	center.add_child(panel)
	add_child(gameover_overlay)


func _refresh_gameover() -> void:
	if gameover_overlay == null:
		return
	if _peer_left:
		return
	var b = _board()
	if not bool(b.game_over):
		_gameover_shown = false
		gameover_overlay.visible = false
		return
	if _gameover_shown:
		return
	_gameover_shown = true
	var app := get_node_or_null("/root/AppState")
	var is_client: bool = app != null and app.is_mp_client()
	var won: bool = (b.winners as Array).has(1 if is_client else 0)
	var drawn: bool = (b.winners as Array).is_empty()
	gameover_title.text = "DRAW" if drawn else ("VICTORY" if won else "DEFEAT")
	gameover_title.add_theme_color_override("font_color", GOLD if won or drawn else ATTACK_RED)
	var why := str((b.rival if won else b.you).get("lose_reason", ""))
	var who := "Your rival" if won else "You"
	if drawn:
		gameover_sub.text = "Nobody won the game."
	elif why != "":
		gameover_sub.text = "%s lost: %s." % [who, why]
	else:
		gameover_sub.text = "You won the game." if won else "You lost the game."
	## Guests in a LAN room can't restart the host's table.
	gameover_again.visible = not is_client
	gameover_overlay.visible = true


func _on_view_board() -> void:
	gameover_overlay.visible = false


func _on_play_again() -> void:
	var app := get_node_or_null("/root/AppState")
	if app != null and app.is_mp():
		_leave_to_menu()
		return
	get_tree().reload_current_scene()


func _build_turn_border() -> void:
	turn_border = Panel.new()
	turn_border.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	turn_border.mouse_filter = Control.MOUSE_FILTER_IGNORE
	turn_border.z_index = 20
	turn_border.visible = false  ## no coloured frame around the window for whose turn it is
	add_child(turn_border)

func _waiting_for_draw() -> bool:
	## Ask the game itself, not a flag copied at the last refresh, so a pick screen answered in between can't leave it stale.
	if session != null and session.engine != null and not _is_guest():
		return session.draw_waiting()
	return session != null and session.pending_draw_anim

func _process(dt: float) -> void:
	_flash_t += dt
	_paint_flash()
	if _hint_hold > 0.0:
		_hint_hold -= dt
		if _hint_hold <= 0.0:
			_paint_hint()

func _paint_flash() -> void:
	var wait := _waiting_for_draw()
	var pulse := 0.5 + 0.5 * sin(_flash_t * TAU * 1.8)
	if draw_btn:
		draw_btn.visible = wait
		if wait:
			var bst := StyleBoxFlat.new()
			bst.bg_color = TURN_GREEN.lerp(GOLD, pulse * 0.7)
			bst.set_corner_radius_all(10)
			draw_btn.add_theme_stylebox_override("normal", bst)
			draw_btn.add_theme_stylebox_override("hover", bst)
			draw_btn.add_theme_color_override("font_color", Color(0.06, 0.1, 0.04))
	_playable_styles = _playable_styles.filter(func(x) -> bool: return x != null)
	for pst in _playable_styles:
		var sb := pst as StyleBoxFlat
		sb.border_color = PLAYABLE_GOLD.lerp(Color(1, 1, 1), pulse * 0.7)
		sb.shadow_color = Color(1.0, 0.84, 0.18, 0.3 + 0.5 * pulse)
		sb.shadow_size = 8 + int(14.0 * pulse)
	if _rival_target:
		_rival_target.add_theme_stylebox_override("panel", _target_style(pulse, _in_attack_mode() and not _pending_attackers.is_empty()))
	if deck_btn:
		if wait:
			var dst := StyleBoxFlat.new()
			dst.draw_center = false
			dst.set_corner_radius_all(6)
			dst.set_border_width_all(5)
			dst.border_color = GOLD.lerp(Color(1, 1, 1), pulse)
			dst.shadow_color = Color(1.0, 0.84, 0.18, 0.35 + 0.4 * pulse)
			dst.shadow_size = 10 + int(10.0 * pulse)
			_deck_frame.add_theme_stylebox_override("panel", dst)
			deck_btn.pivot_offset = deck_btn.size * 0.5
			deck_btn.scale = Vector2.ONE * (1.0 + 0.07 * pulse)
			_deck_flashing = true
		elif _deck_flashing:
			_deck_flashing = false
			deck_btn.scale = Vector2.ONE
			_deck_frame.add_theme_stylebox_override("panel", _deck_style)
	if turn_border and wait:
		var st := StyleBoxFlat.new()
		st.bg_color = Color(0, 0, 0, 0)
		st.draw_center = false
		st.set_border_width_all(10)
		st.border_color = TURN_GREEN.lerp(Color(0.65, 1.0, 0.5), pulse)
		turn_border.add_theme_stylebox_override("panel", st)

## Scrollable play-by-play: casts, summons, activations, attacks, blocks, damage, life.
func _build_history_panel() -> void:
	history_panel = PanelContainer.new()
	history_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	history_panel.anchor_left = 1.0
	history_panel.anchor_right = 1.0
	history_panel.anchor_top = 0.0
	history_panel.anchor_bottom = 1.0
	history_panel.offset_left = -(SIDE_W + 352)
	history_panel.offset_right = -(SIDE_W + 10)
	history_panel.offset_top = 92
	history_panel.offset_bottom = -170
	history_panel.z_index = 30
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.border_color = GOLD.darkened(0.3)
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.content_margin_left = 10
	st.content_margin_right = 6
	st.content_margin_top = 8
	st.content_margin_bottom = 8
	history_panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "History"
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_font_size_override("font_size", 15)
	head.add_child(title)
	var close := Button.new()
	close.text = "Hide"
	close.focus_mode = Control.FOCUS_NONE
	close.pressed.connect(_toggle_history)
	head.add_child(close)
	col.add_child(head)
	history_text = RichTextLabel.new()
	history_text.bbcode_enabled = true
	history_text.scroll_active = true
	history_text.scroll_following = true
	history_text.selection_enabled = true
	history_text.size_flags_vertical = SIZE_EXPAND_FILL
	history_text.add_theme_font_size_override("normal_font_size", 13)
	history_text.add_theme_font_size_override("bold_font_size", 13)
	history_text.meta_underlined = false
	history_text.meta_hover_started.connect(_on_history_meta_hover)
	history_text.meta_hover_ended.connect(func(_m: Variant) -> void: _on_unhover_card())
	col.add_child(history_text)
	history_panel.add_child(col)
	history_panel.visible = true
	add_child(history_panel)


func _on_history_meta_hover(meta: Variant) -> void:
	var card: Variant = _history_cards.get(str(meta))
	if card is Dictionary:
		if hover_wrap != null:
			hover_wrap.z_index = 40
		_on_hover_card(_with_catalog_art(card))


## A card dictionary from the history (name, type, text) plus its Scryfall art when the catalog has it.
func _with_catalog_art(card: Dictionary) -> Dictionary:
	var d: Dictionary = card.duplicate()
	var cat := _catalog()
	if cat != null and cat.has_method("find_by_name"):
		var found: Variant = cat.find_by_name(str(d.get("name", "")))
		if found is Dictionary and not (found as Dictionary).is_empty():
			var row: Dictionary = found
			d["scryfall_id"] = str(row.get("id", ""))
			var imgs: Variant = row.get("images", {})
			if imgs is Dictionary:
				d["images"] = imgs
				d["imageUrl"] = str((imgs as Dictionary).get("normal", (imgs as Dictionary).get("small", "")))
	return d


func _toggle_history() -> void:
	if history_panel:
		history_panel.visible = not history_panel.visible
		if history_button != null:
			history_button.text = "Hide history" if history_panel.visible else "History"
		_history_shown = -1
		_paint_history()


func _paint_history() -> void:
	if history_text == null or history_panel == null or not history_panel.visible:
		return
	if session == null or session.view == null:
		return
	var lines: Array = session.view.history
	if lines.size() == _history_shown:
		return
	_history_shown = lines.size()
	var out := ""
	_history_cards.clear()
	for entry in lines:
		var d: Dictionary = entry
		var t := str(d.get("t", "")).replace("[", "(").replace("]", ")")
		## Card names are links: hover one to see the whole card, art and rules text included.
		var ci := 0
		for c in d.get("cards", []):
			var cd: Dictionary = c
			var cname := str(cd.get("name", "")).replace("[", "(").replace("]", ")")
			var at := t.find(cname)
			if cname == "" or at < 0:
				continue
			var meta := "c%d_%d" % [_history_cards.size(), ci]
			_history_cards[meta] = cd
			ci += 1
			t = t.substr(0, at) + "[url=%s][u]%s[/u][/url]" % [meta, cname] + t.substr(at + cname.length())
		match str(d.get("k", "info")):
			"turn":
				out += "\n[b][color=#f2c94c]%s[/color][/b]\n" % t
			"step":
				out += "[color=#6f7a78]· %s[/color]\n" % t
			"you":
				out += "[color=#cfe9c6]%s[/color]\n" % t
			"rival":
				out += "[color=#f0a79c]%s[/color]\n" % t
			_:
				out += "[color=#b9c0bf]%s[/color]\n" % t
	history_text.text = out


## Text chat for online matches: bottom right, to the left of the deck.
var chat_panel: PanelContainer
var chat_log_box: RichTextLabel
var chat_input: LineEdit

func _build_chat() -> void:
	chat_panel = PanelContainer.new()
	chat_panel.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	chat_panel.anchor_left = 1.0
	chat_panel.anchor_top = 1.0
	chat_panel.anchor_right = 1.0
	chat_panel.anchor_bottom = 1.0
	chat_panel.offset_left = -(SIDE_W + 12 + 106 + 12 + CHAT_W)
	chat_panel.offset_top = -128
	chat_panel.offset_right = -(SIDE_W + 12 + 106 + 12)
	chat_panel.offset_bottom = -16
	chat_panel.z_index = 25
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.05, 0.06, 0.08, 0.88)
	st.border_color = GOLD.darkened(0.3)
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.content_margin_left = 8
	st.content_margin_right = 8
	st.content_margin_top = 6
	st.content_margin_bottom = 6
	chat_panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 4)
	chat_log_box = RichTextLabel.new()
	chat_log_box.bbcode_enabled = true
	chat_log_box.scroll_following = true
	chat_log_box.size_flags_vertical = SIZE_EXPAND_FILL
	chat_log_box.add_theme_font_size_override("normal_font_size", 13)
	chat_log_box.add_theme_font_size_override("bold_font_size", 13)
	col.add_child(chat_log_box)
	chat_input = LineEdit.new()
	chat_input.placeholder_text = "Chat — press Enter to send"
	chat_input.max_length = 200
	chat_input.text_submitted.connect(_on_chat_submit)
	col.add_child(chat_input)
	chat_panel.add_child(col)
	var app := get_node_or_null("/root/AppState")
	chat_panel.visible = app != null and app.is_mp()
	add_child(chat_panel)
	var net := get_node_or_null("/root/GameNet")
	if net != null and not net.chat_received.is_connected(_on_chat_received):
		net.chat_received.connect(_on_chat_received)
	if net != null and not net.menu_received.is_connected(_on_menu_received):
		net.menu_received.connect(_on_menu_received)
	if net != null and not net.override_asked.is_connected(_on_override_asked):
		net.override_asked.connect(_on_override_asked)
	if net != null and not net.peer_left.is_connected(_on_peer_left):
		net.peer_left.connect(_on_peer_left)
	## A dropped connection is not the end: the seat is held and the game waits (AUDIT-016).
	if net != null and not net.peer_dropped.is_connected(_on_peer_dropped):
		net.peer_dropped.connect(_on_peer_dropped)
		net.peer_rejoined.connect(_on_peer_rejoined)
		net.connection_lost.connect(_on_connection_lost)
		net.connection_restored.connect(_on_connection_restored)
	_net_banner = Label.new()
	_net_banner.visible = false
	_net_banner.z_index = 80
	_net_banner.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_net_banner.add_theme_font_size_override("font_size", 18)
	_net_banner.add_theme_color_override("font_color", Color(1, 0.95, 0.75))
	var banner_bg := StyleBoxFlat.new()
	banner_bg.bg_color = Color(0.45, 0.12, 0.08, 0.95)
	banner_bg.set_corner_radius_all(8)
	banner_bg.content_margin_left = 16
	banner_bg.content_margin_right = 16
	banner_bg.content_margin_top = 6
	banner_bg.content_margin_bottom = 6
	_net_banner.add_theme_stylebox_override("normal", banner_bg)
	_net_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
	_net_banner.offset_top = 48
	add_child(_net_banner)
	if net != null and not net.notice_received.is_connected(_set_status):
		net.notice_received.connect(_set_status)


func _on_chat_submit(text: String) -> void:
	var net := get_node_or_null("/root/GameNet")
	if net != null:
		net.send_chat(text)
	chat_input.text = ""
	## Back to the game so Space / Enter keep working for the table.
	chat_input.release_focus()


func _on_chat_received(sender: String, text: String, mine: bool) -> void:
	if chat_log_box == null:
		return
	var clean := text.replace("[", "[lb]")
	var color := "#f0c850" if mine else "#7fd0ff"
	chat_log_box.append_text("[color=%s][b]%s:[/b][/color] %s\n" % [color, sender.replace("[", "[lb]"), clean])

const CARD_BACK := "res://assets/ui/card_back.jpg"
const DECK_SIZE := Vector2(106, 148)
var _deck_frame: Panel
var _deck_count: Label
static var _card_back_tex: Texture2D = null


## The standard Magic card back (assets/ui/card_back.jpg), read straight from the file so it needs no import step.
## Resized once with Lanczos to twice its on-screen size and given mipmaps, so it stays sharp instead of aliasing.
static func _card_back() -> Texture2D:
	if _card_back_tex == null:
		var img := Image.load_from_file(ProjectSettings.globalize_path(CARD_BACK))
		if img != null and not img.is_empty():
			img.resize(int(DECK_SIZE.x * 2.0), int(DECK_SIZE.y * 2.0), Image.INTERPOLATE_LANCZOS)
			img.generate_mipmaps()
			_card_back_tex = ImageTexture.create_from_image(img)
	return _card_back_tex


func _build_deck_pile() -> void:
	deck_btn = Button.new()
	deck_btn.custom_minimum_size = DECK_SIZE
	deck_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	deck_btn.anchor_left = 1.0
	deck_btn.anchor_top = 1.0
	deck_btn.anchor_right = 1.0
	deck_btn.anchor_bottom = 1.0
	## Right edge sits just left of the sidebar (SIDE_W wide) so the deck never overlaps its gold edge.
	deck_btn.offset_right = -(SIDE_W + 12)
	deck_btn.offset_left = deck_btn.offset_right - DECK_SIZE.x
	deck_btn.offset_bottom = -12
	deck_btn.offset_top = deck_btn.offset_bottom - DECK_SIZE.y
	deck_btn.z_index = 25
	var empty := StyleBoxEmpty.new()
	for sname in ["normal", "hover", "pressed", "focus", "disabled"]:
		deck_btn.add_theme_stylebox_override(sname, empty)
	deck_btn.pressed.connect(_on_click_library)
	deck_btn.tooltip_text = "Your library. On your turn it glows: click it to draw."
	## The library is a face-down card: the Magic card back, with the card count over it.
	var back := _card_back()
	if back != null:
		var pic := TextureRect.new()
		pic.texture = back
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		deck_btn.add_child(pic)
	else:
		var flat := ColorRect.new()
		flat.color = Color(0.38, 0.12, 0.08)
		flat.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flat.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		deck_btn.add_child(flat)
	_deck_count = Label.new()
	_deck_count.text = "92"
	_deck_count.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_deck_count.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deck_count.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_deck_count.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	_deck_count.add_theme_font_size_override("font_size", 24)
	_deck_count.add_theme_color_override("font_color", Color(1, 0.96, 0.82))
	_deck_count.add_theme_color_override("font_outline_color", Color(0, 0, 0, 0.95))
	_deck_count.add_theme_constant_override("outline_size", 8)
	deck_btn.add_child(_deck_count)
	## A frame over the art: a dark rim with a drop shadow normally, a pulsing gold glow while it is time to draw.
	_deck_frame = Panel.new()
	_deck_frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	_deck_frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var fs := StyleBoxFlat.new()
	fs.draw_center = false
	fs.set_border_width_all(2)
	fs.border_color = Color(0.05, 0.04, 0.03)
	fs.set_corner_radius_all(7)
	fs.shadow_color = Color(0, 0, 0, 0.6)
	fs.shadow_size = 8
	fs.shadow_offset = Vector2(3, 5)
	_deck_style = fs
	_deck_frame.add_theme_stylebox_override("panel", fs)
	deck_btn.add_child(_deck_frame)
	add_child(deck_btn)

func _build_draw_button() -> void:
	draw_btn = Button.new()
	draw_btn.text = "Draw"
	draw_btn.custom_minimum_size = Vector2(156, 58)
	draw_btn.set_anchors_preset(Control.PRESET_BOTTOM_RIGHT)
	draw_btn.anchor_left = 1.0
	draw_btn.anchor_top = 1.0
	draw_btn.anchor_right = 1.0
	draw_btn.anchor_bottom = 1.0
	draw_btn.offset_left = -186
	draw_btn.offset_top = -80
	draw_btn.offset_right = -18
	draw_btn.offset_bottom = -16
	draw_btn.z_index = 25
	draw_btn.add_theme_font_size_override("font_size", 24)
	draw_btn.pressed.connect(_on_click_library)
	draw_btn.visible = false
	add_child(draw_btn)

func _paint_turn_border() -> void:
	if turn_border == null:
		return
	if _waiting_for_draw():
		return
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0, 0, 0, 0)
	st.draw_center = false
	st.set_border_width_all(8)
	st.border_color = TURN_GREEN if bool(_board().active_is_you) else TURN_RED
	turn_border.add_theme_stylebox_override("panel", st)

## Keyword notes under the hovered card (KeywordDb): what each keyword does.
var hover_notes: Label


func _build_hover() -> void:
	## The enlarged card shows at the side of the table away from the pointer (see _place_hover), not over the middle of the board.
	hover_wrap = CenterContainer.new()
	hover_wrap.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
	hover_wrap.offset_left = -320
	hover_wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_wrap.z_index = 40
	hover_wrap.visible = false
	var col := VBoxContainer.new()
	col.mouse_filter = Control.MOUSE_FILTER_IGNORE
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	hover_art = TextureRect.new()
	hover_art.custom_minimum_size = Vector2(280, 392)
	hover_art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	hover_art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	hover_art.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_name = Label.new()
	hover_name.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hover_name.add_theme_font_size_override("font_size", 18)
	hover_name.add_theme_color_override("font_color", GOLD)
	hover_name.mouse_filter = Control.MOUSE_FILTER_IGNORE
	hover_notes = Label.new()
	hover_notes.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	hover_notes.custom_minimum_size = Vector2(280, 0)
	hover_notes.add_theme_font_size_override("font_size", 12)
	hover_notes.add_theme_color_override("font_color", Color(0.93, 0.91, 0.86))
	hover_notes.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var nbg := StyleBoxFlat.new()
	nbg.bg_color = Color(0, 0, 0, 0.78)
	nbg.set_corner_radius_all(6)
	nbg.content_margin_left = 8
	nbg.content_margin_right = 8
	nbg.content_margin_top = 5
	nbg.content_margin_bottom = 5
	hover_notes.add_theme_stylebox_override("normal", nbg)
	col.add_child(hover_art)
	col.add_child(hover_name)
	col.add_child(hover_notes)
	hover_wrap.add_child(col)
	add_child(hover_wrap)


## Puts the enlarged card on the side of the table away from the pointer, so it never covers what is being pointed at.
func _place_hover() -> void:
	## (the inspector and a target list dock at the right, so the preview goes left while either is open)
	var right_busy := _inspector != null or (_choice_dialog != null and _choice_dialog.visible and _choice_dialog.docked)
	var on_left := right_busy or get_global_mouse_position().x > get_global_rect().get_center().x
	if on_left:
		hover_wrap.set_anchors_and_offsets_preset(PRESET_LEFT_WIDE)
		hover_wrap.offset_right = 320
	else:
		hover_wrap.set_anchors_and_offsets_preset(PRESET_RIGHT_WIDE)
		hover_wrap.offset_left = -320


## "Flying: Can be blocked only by creatures with flying or reach." for each keyword the card has now, and the lines the game
## can't play yet.
static func hover_note_text(card: Dictionary) -> String:
	var lines: PackedStringArray = []
	for kw in card.get("keywords", []):
		var info := KeywordDb.lookup(str(kw))
		lines.append("%s: %s" % [str(kw), str(info.get("note", ""))] if not info.is_empty() else str(kw))
	var unsupported: Array = card.get("unsupported", [])
	if not unsupported.is_empty():
		lines.append("⚠ Not played by the game yet: " + " / ".join(PackedStringArray(unsupported)))
	return "\n".join(lines)


func _on_hover_card(card: Dictionary) -> void:
	if hover_wrap == null:
		return
	_place_hover()
	hover_notes.text = hover_note_text(card)
	hover_notes.visible = hover_notes.text != ""
	hover_name.text = str(card.get("name", ""))
	if hover_printed != null:
		hover_printed.queue_free()
		hover_printed = null
	var cat := _catalog()
	var tex: Texture2D = null
	if cat and CardFaceScript.mode(card) == CardFaceScript.MODE_ART:
		tex = cat.texture_for(card, "normal")
		if tex == null:
			tex = cat.texture_for(card, "small")
	hover_art.texture = tex
	hover_art.visible = tex != null
	hover_name.visible = tex != null
	if tex == null:
		hover_printed = _make_card_face(card, Vector2(280, 392))
		var col := hover_wrap.get_child(0)
		col.add_child(hover_printed)
		col.move_child(hover_printed, 0)
	hover_wrap.visible = true
	hover_wrap.modulate = Color(1, 1, 1, 0)
	hover_wrap.scale = Vector2(0.82, 0.82)
	hover_wrap.pivot_offset = hover_wrap.size * 0.5
	var tw := create_tween()
	tw.set_parallel(true)
	tw.tween_property(hover_wrap, "modulate:a", 1.0, 0.12)
	tw.tween_property(hover_wrap, "scale", Vector2.ONE, 0.12)

func _on_unhover_card() -> void:
	if hover_wrap:
		hover_wrap.visible = false

func _card_chip(card: Dictionary, compact: bool = false, from_hand: bool = false, chip_size: Vector2 = Vector2.ZERO) -> Button:
	var b := Button.new()
	b.clip_contents = true
	b.custom_minimum_size = chip_size if chip_size != Vector2.ZERO else (BOARD_CHIP if compact else HAND_CHIP)
	var selected: bool = str(card.get("id", "")) == str(_board().selected_id)
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0, 0, 0, 0)
	st.draw_center = false
	st.set_corner_radius_all(6)
	st.set_border_width_all(2)
	st.border_color = SELECT_BLUE if selected else Color(0, 0, 0, 0.55)
	if from_hand and bool(card.get("playable", false)):
		## Gold border: the rules let you play this right now and you have the mana for it.
		st.border_color = PLAYABLE_GOLD
		st.set_border_width_all(8)
		st.set_corner_radius_all(8)
		st.shadow_color = Color(1.0, 0.84, 0.18, 0.55)
		st.shadow_size = 12
		_playable_styles.append(st)
		b.tooltip_text = "You can play this now.\n%s" % str(card.get("cost_note", ""))
	var combat_color: Variant = _combat_border(card)
	if combat_color is Color:
		st.border_color = combat_color
		st.set_border_width_all(3)
	if compact and bool(card.get("summoning_sick", false)):
		## CR 302.6: shown dimmed until it can attack.
		b.modulate = Color(1, 1, 1, 0.62)
		b.tooltip_text = "Summoning sick — can attack (and use {T} abilities) on your next turn."
	## Choosing a target: legal targets glow red and can be clicked; everything else is dimmed (not a legal target).
	if not _targeting.is_empty() and not from_hand:
		if _targeting.has(str(card.get("id", ""))):
			st.border_color = TARGET_GLOW
			st.set_border_width_all(6)
			st.shadow_color = Color(TARGET_GLOW.r, TARGET_GLOW.g, TARGET_GLOW.b, 0.6)
			st.shadow_size = 10
			b.modulate = Color(1, 1, 1, 1)
			b.mouse_default_cursor_shape = Control.CURSOR_POINTING_HAND
			b.tooltip_text = "Legal target: click to choose it."
		else:
			b.modulate = Color(1, 1, 1, 0.38)
			b.tooltip_text = "Not a legal target."
	st.content_margin_left = 0
	st.content_margin_right = 0
	st.content_margin_top = 0
	st.content_margin_bottom = 0
	var plain := StyleBoxEmpty.new()
	b.add_theme_stylebox_override("normal", plain)
	b.add_theme_stylebox_override("hover", plain)
	b.add_theme_stylebox_override("pressed", plain)
	b.add_theme_stylebox_override("focus", plain)
	b.text = ""
	var face := _make_card_face(card, b.custom_minimum_size)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	## The border is drawn on top of the card art. As the button's own style it sat underneath the art
	## and only a thin sliver showed.
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	frame.add_theme_stylebox_override("panel", st)
	b.add_child(frame)
	## Loyalty, counters, current power/toughness and attachments, on a strip across the bottom of a permanent.
	var badge := str(card.get("badge", ""))
	if compact and _pending_attackers.has(str(card.get("id", ""))) and _attack_aims.has(str(card.get("id", ""))):
		badge = "→ %s  %s" % [str(_board().find_card(str(_attack_aims[str(card.get("id", ""))])).get("name", "")), badge]
	if compact and badge != "":
		var strip := Label.new()
		strip.text = badge
		strip.mouse_filter = Control.MOUSE_FILTER_IGNORE
		strip.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		strip.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		strip.add_theme_font_size_override("font_size", 11)
		strip.add_theme_color_override("font_color", Color(1, 0.95, 0.75))
		var sbg := StyleBoxFlat.new()
		sbg.bg_color = Color(0, 0, 0, 0.72)
		sbg.set_corner_radius_all(4)
		strip.add_theme_stylebox_override("normal", sbg)
		strip.set_anchors_and_offsets_preset(Control.PRESET_BOTTOM_WIDE)
		strip.offset_top = -22
		b.add_child(strip)
		b.tooltip_text = (b.tooltip_text + "\n" + badge).strip_edges()
	## A card with rules text the game can't carry out yet is marked, so a card that "did nothing" is explained, not a mystery.
	var unsupported: Array = card.get("unsupported", [])
	if not unsupported.is_empty():
		var mark := Label.new()
		mark.text = "!"
		mark.mouse_filter = Control.MOUSE_FILTER_IGNORE
		mark.add_theme_font_size_override("font_size", 12)
		mark.add_theme_color_override("font_color", Color(0.1, 0.06, 0.0))
		var mbg := StyleBoxFlat.new()
		mbg.bg_color = Color(1.0, 0.72, 0.18, 0.95)
		mbg.set_corner_radius_all(8)
		mbg.content_margin_left = 5
		mbg.content_margin_right = 5
		mark.add_theme_stylebox_override("normal", mbg)
		mark.set_anchors_and_offsets_preset(Control.PRESET_TOP_RIGHT)
		mark.offset_left = -20
		mark.offset_top = 2
		mark.offset_right = -2
		b.add_child(mark)
		b.tooltip_text = (b.tooltip_text + "\nThe game can't play this part yet — apply it by hand:\n• " + "\n• ".join(PackedStringArray(unsupported))).strip_edges()
	var cid := str(card.get("id", ""))
	b.mouse_entered.connect(_on_hover_card.bind(card.duplicate()))
	b.mouse_exited.connect(_on_unhover_card)
	if from_hand:
		b.pressed.connect(_on_hand_card.bind(cid))
	else:
		b.pressed.connect(_on_select.bind(cid))
	if not from_hand:
		b.gui_input.connect(_on_chip_input.bind(cid))
	else:
		## Right-click for its menu; drag it onto your battlefield to play it.
		b.gui_input.connect(_on_hand_chip_input.bind(cid))
		b.set_drag_forwarding(_drag_card.bind(card.duplicate(), "hand"), Callable(), Callable())
	## ⚡ one of your permanents with an ability you can use right now.
	if not from_hand and _active_ids.has(cid):
		var bolt := Label.new()
		bolt.text = "⚡"
		bolt.mouse_filter = Control.MOUSE_FILTER_IGNORE
		bolt.add_theme_font_size_override("font_size", 12)
		bolt.add_theme_color_override("font_color", Color(0.02, 0.08, 0.12))
		var bbg := StyleBoxFlat.new()
		bbg.bg_color = ACTIVE_BLUE
		bbg.set_corner_radius_all(7)
		bbg.content_margin_left = 3
		bbg.content_margin_right = 3
		bolt.add_theme_stylebox_override("normal", bbg)
		bolt.set_anchors_and_offsets_preset(Control.PRESET_TOP_LEFT)
		bolt.offset_left = 2
		bolt.offset_top = 2
		b.add_child(bolt)
		b.tooltip_text = ("⚡ Has an ability you can use now: click it, or right-click for its menu.\n" + b.tooltip_text).strip_edges()
	return b

func _clear(node: Node) -> void:
	while node.get_child_count() > 0:
		var child := node.get_child(0)
		node.remove_child(child)
		child.queue_free()

func _fill_zone(container: HBoxContainer, cards: Array, do_tap: bool = false) -> void:
	_clear(container)
	var side := "you" if you_zones.values().has(container) else "rival"
	for card in cards:
		var chip := _card_chip(card, true, false)
		container.add_child(chip)
		if do_tap:
			_apply_tap_visual(chip, card)
		## Drag and drop: your creature can be dragged onto the rival's side to attack; a drop on any card counts for its side.
		var drag_fn := _drag_card.bind(card.duplicate(), "battlefield") if side == "you" else Callable()
		chip.set_drag_forwarding(drag_fn, _can_drop_on.bind(side, str((card as Dictionary).get("id", ""))), _drop_on.bind(side, str((card as Dictionary).get("id", ""))))


# Drag and drop ---------------------------------------------------------------------------------------------------------
# A hand card dropped on your battlefield is played (the same as clicking it); one of your creatures dropped on the rival's side
# joins the attack (the same as double-clicking it). Data: {"aetherfold": "hand" | "battlefield", "id": card id}.

func _drag_card(_at: Vector2, card: Dictionary, from: String) -> Variant:
	var cid := str(card.get("id", ""))
	if cid == "" or not _targeting.is_empty():
		return null
	if from == "battlefield" and not bool(card.get("ready_to_attack", false)):
		return null
	var preview := _make_card_face(card, BOARD_CHIP * 1.3)
	preview.modulate = Color(1, 1, 1, 0.85)
	if is_inside_tree():
		set_drag_preview(preview)
	else:
		preview.free()
	return {"aetherfold": from, "id": cid}


## (`onto`: the card it's dropped on: a creature can go onto a planeswalker or battle it attacks, also a battle on your own side)
func _can_drop_on(_at: Vector2, data: Variant, side: String, onto: String = "") -> bool:
	if not (data is Dictionary) or not (data as Dictionary).has("aetherfold"):
		return false
	var from := str((data as Dictionary).get("aetherfold", ""))
	if from == "battlefield" and onto != "" and _board() != null and (_board().attackable as Array).has(onto):
		return true
	return (from == "hand" and side == "you") or (from == "battlefield" and side == "rival")


func _drop_on(_at: Vector2, data: Variant, side: String, onto: String = "") -> void:
	if not _can_drop_on(_at, data, side, onto):
		return
	var cid := str((data as Dictionary).get("id", ""))
	if str((data as Dictionary).get("aetherfold", "")) == "hand":
		_on_hand_card(cid)
	elif onto != "" and (_board().attackable as Array).has(onto):
		if not _pending_attackers.has(cid):
			_on_card_double_click(cid)
		if _pending_attackers.has(cid):
			_attack_aims[cid] = onto
			_set_status("%s will attack %s. Pick more, or press Attack." % [str(_board().find_card(cid).get("name", "It")), str(_board().find_card(onto).get("name", "that"))])
			_refresh()
	else:
		_on_card_double_click(cid)


## The whole field, its rows and their scroll areas accept drops too (a drop over a control that stops the mouse goes no further).
func _wire_drop_zones(zones: Dictionary, side: String) -> void:
	var field: Variant = zones.get("__field")
	if field is Control:
		(field as Control).set_drag_forwarding(Callable(), _can_drop_on.bind(side), _drop_on.bind(side))
	for key in zones.keys():
		var row: Variant = zones[key]
		if str(key).begins_with("__") or not (row is Control):
			continue
		(row as Control).set_drag_forwarding(Callable(), _can_drop_on.bind(side), _drop_on.bind(side))
		var scroll := (row as Control).get_parent()
		if scroll is Control:
			(scroll as Control).set_drag_forwarding(Callable(), _can_drop_on.bind(side), _drop_on.bind(side))

func _apply_tap_visual(chip: Control, card: Dictionary) -> void:
	var cid := str(card.get("id", ""))
	var now := bool(card.get("tapped", false))
	var was := bool(_was_tapped.get(cid, false))
	chip.pivot_offset = Vector2(BOARD_CHIP.x * 0.5, BOARD_CHIP.y * 0.5)
	chip.clip_contents = false
	if now and not was:
		chip.rotation_degrees = 0.0
		var tw := chip.create_tween()
		tw.tween_property(chip, "rotation_degrees", 90.0, 0.28).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	elif now:
		chip.rotation_degrees = 90.0
	elif was:
		chip.rotation_degrees = 90.0
		var tw2 := chip.create_tween()
		tw2.tween_property(chip, "rotation_degrees", 0.0, 0.24).set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	else:
		chip.rotation_degrees = 0.0
	_was_tapped[cid] = now

## Each player's field gets the playmat for their commander's color identity.
func _apply_mats() -> void:
	## The mats come from the view's commander colors, so a guest (who has no engine of its own) gets them too.
	var b = _board()
	_set_mat(you_zones, b.you.get("identity", []))
	_set_mat(rival_zones, b.rival.get("identity", []))

func _set_mat(zones: Dictionary, identity: Array) -> void:
	var letters := PackedStringArray()
	for c in identity:
		letters.append(str(c))
	for node_key in MAT_NODES.values():
		var anim = zones.get(node_key)
		if anim == null:
			continue
		## The first time snaps straight to the commander's colors; later changes play the transition,
		## but only on the mat that is on screen (a hidden one just switches).
		var first: bool = not anim.has_meta("shown")
		anim.set_meta("shown", true)
		anim.set_identity("".join(letters), not first and anim.visible)
	var mat := zones.get("__mat") as TextureRect
	if mat == null or not mat.visible:
		return  ## the felt picture is only loaded while it is the one on show
	var file := Mats.file_for(identity)
	if str(mat.get_meta("file", "")) == file:
		return
	mat.set_meta("file", file)
	mat.texture = Mats.texture(file)

## Playmat style chosen in Menu ▸ Playmat (saved in the player profile): battlefield, aether or painted.
func _mat_style() -> String:
	var app := get_node_or_null("/root/AppState")
	if app == null:
		return "battlefield"
	var s := str(app.get("playmat_style"))
	return s if MAT_STYLES.has(s) else "battlefield"

func _show_mat_mode(zones: Dictionary) -> void:
	var style := _mat_style()
	for st in MAT_NODES:
		var anim = zones.get(MAT_NODES[st])
		if anim != null:
			anim.visible = st == style
			anim.paused = st != style  ## hidden mats stop animating
	var mat := zones.get("__mat") as TextureRect
	if mat != null:
		mat.visible = style == "painted"

func _on_toggle_mats() -> void:
	var app := get_node_or_null("/root/AppState")
	var next: String = MAT_STYLES[(MAT_STYLES.find(_mat_style()) + 1) % MAT_STYLES.size()]
	if app != null and app.has_method("set_playmat_style"):
		app.set_playmat_style(next)
	for zones in [you_zones, rival_zones]:
		_show_mat_mode(zones)
	if session != null:
		_apply_mats()  ## loads the felt picture if it was just switched on
	_paint_mat_toggle()

func _paint_mat_toggle() -> void:
	if mat_toggle_btn:
		mat_toggle_btn.text = "Playmat: %s" % MAT_STYLE_NAMES[_mat_style()]

## A quick flash on a player's mat when their life total changes: red for a loss, gold for a gain.
func _pulse_on_life(zones: Dictionary, life: int) -> void:
	var live = zones.get(MAT_NODES.get(_mat_style(), "__live"))
	var before := int(zones.get("__life", life))
	zones["__life"] = life
	if live == null or not live.visible or life == before:
		return
	if life < before:
		live.pulse(Color(1.0, 0.18, 0.12), clampf(0.45 + 0.08 * (before - life), 0.45, 1.0), 0.8)
	else:
		live.pulse(Color(1.0, 0.85, 0.35), 0.5, 0.9)

## A guest's table has no engine of its own: its stand-in session mirrors the host's view, so the checks that ask the
## session (can I play yet?) work, and the card you select stays yours instead of following the host's selection.
func _sync_guest() -> void:
	var app := get_node_or_null("/root/AppState")
	if app == null or not app.is_mp_client() or session == null:
		return
	var net := get_node_or_null("/root/GameNet")
	if net == null or net.last_view == null:
		return
	var v: TableView = net.last_view
	session.match_start = v.match_start
	session.view = v
	if not bool(v.active_is_you):
		_guest_attack = false
	session.pending_draw_anim = bool(v.draw_waiting_you)
	v.selected_id = session.selected_id


## While a target is being chosen: the ids (as strings) of the cards on the table that are legal targets. They glow and can be
## clicked to pick them; every other card is dimmed. Empty when no target is being chosen.
var _targeting: Dictionary = {}
const TARGET_GLOW := Color(0.98, 0.36, 0.30)


func _target_set() -> Dictionary:
	var out := {}
	var p: Dictionary = _current_prompt()
	if str(p.get("kind", "")) != "target":
		return out
	for o in p.get("options", []):
		if str((o as Dictionary).get("target_kind", "card")) == "card":
			out[str((o as Dictionary).get("value", ""))] = true
	return out


func _refresh() -> void:
	## (the table turns to the seat you play now, when you control another player)
	if session != null and session.engine != null and not _is_guest():
		session.follow()
	_sync_guest()
	var b = _board()
	_apply_mats()
	_playable_styles.clear()
	_targeting = _target_set()
	## (the "targeting" key marks that a target prompt is open even if no card on the table can be picked: players only)
	if str(_current_prompt().get("kind", "")) == "target":
		_targeting["targeting"] = true
	_active_ids = session.active_ability_ids() if session != null and session.engine != null and not _is_guest() else {}
	header_label.text = b.header_text()
	_paint_life(you_life, int(b.you["life"]))
	_paint_life(rival_life, int(b.rival["life"]))
	_pulse_on_life(you_zones, int(b.you["life"]))
	_pulse_on_life(rival_zones, int(b.rival["life"]))
	_paint_cmdr_damage(you_cmdr_label, b.you)
	_paint_cmdr_damage(rival_cmdr_label, b.rival)
	if rival_title_label:
		rival_title_label.text = _rival_name()
		var rs := str(b.rival.get("status", ""))
		if rs != "":
			rival_title_label.text += " · " + rs
		rival_title_label.tooltip_text = rs
	if you_title_label:
		var ys := str(b.you.get("status", ""))
		you_title_label.text = ys
		you_title_label.tooltip_text = ys
	_fill_zone(you_zones["Creatures"], b.you["creatures"], true)
	_fill_zone(you_zones["Non-creature permanents"], b.you["noncreatures"])
	_fill_zone(you_zones["Lands"], b.you["lands"], true)
	_fill_zone(rival_zones["Creatures"], b.rival["creatures"], true)
	_fill_zone(rival_zones["Non-creature permanents"], b.rival["noncreatures"])
	_fill_zone(rival_zones["Lands"], b.rival["lands"], true)
	_clear(hand_row)
	for card in b.you["hand"]:
		hand_row.add_child(_card_chip(card, false, true))
	_set_pile("you", b.you)
	_set_pile("rival", b.rival)
	_fill_command(you_cmd_row, b.you["command"], true)
	_fill_command(rival_cmd_row, b.rival["command"], false)
	_paint_phase_track()
	_paint_history()
	if _hint_hold <= 0.0:
		_paint_hint()
	if deck_btn:
		var top_card: Dictionary = b.you.get("library_top", {})
		_deck_count.text = "%d" % int(b.you["library"]) if top_card.is_empty() else "%d\n▲ %s" % [int(b.you["library"]), str(top_card.get("name", "?"))]
		if _waiting_for_draw():
			deck_btn.tooltip_text = "Your draw step: click to draw a card."
		else:
			deck_btn.tooltip_text = "Library: %d cards." % int(b.you["library"]) + ("" if top_card.is_empty() else "\nTop card: %s" % str(top_card.get("name", "?")))
	var selected: Dictionary = b.find_card(b.selected_id)
	if selected.is_empty() and not b.you["hand"].is_empty():
		_set_selected(str(b.you["hand"].back()["id"]))
		selected = _board().find_card(_board().selected_id)
	if not selected.is_empty():
		inspector_title.text = str(selected["name"])
		inspector_type.text = str(selected["type"])
		inspector_text.text = str(selected["text"])
		var not_played: Array = selected.get("unsupported", [])
		if not not_played.is_empty():
			inspector_text.text = "⚠ Not played by the game yet (do it by hand): " + " / ".join(PackedStringArray(not_played)) + "\n\n" + inspector_text.text
			inspector_text.max_lines_visible = 8
		else:
			inspector_text.max_lines_visible = 4
		var cat := _catalog()
		var art: Texture2D = null
		if cat:
			art = cat.texture_for(selected, "small")
		inspector_art.texture = art
	_paint_turn_border()
	_paint_library_btn()
	_paint_match_buttons()
	_refresh_ability_panel()
	_refresh_inspector()
	_update_prompts()
	_refresh_mulligan()
	_refresh_coin()
	_refresh_debug()
	_refresh_gameover()
	var app := get_node_or_null("/root/AppState")
	var net := get_node_or_null("/root/GameNet")
	if app != null and app.mp_role == "host" and net != null and session != null and session.view != null:
		net.broadcast_view(session.view_for_guest())
	if session != null and session.view != null:
		if session.engine != null and session.engine.is_over():
			_set_status(str(session.view.prompt))
		elif not session.pending_draw_anim and str(session.view.prompt) != "" and log_label:
			log_label.text = str(session.view.prompt)

func _short_cmd(player: Dictionary) -> String:
	var cmd: Array = (player["command"] as Array).filter(func(c: Dictionary) -> bool: return not bool(c.get("emblem", false)))
	if cmd.is_empty():
		return "—"
	var n := str(cmd[0]["name"])
	var cut := n.find(",")
	return n.substr(0, cut) if cut > 0 else n

func _set_pile(who: String, player: Dictionary) -> void:
	var lib = pile_labels["%s_library" % who]
	lib.text = str(player["library"])
	## ("you may look at the top card of their library any time": it's played with a click on your own library)
	if who == "rival":
		var seen: Dictionary = (player.get("library_top_for", {}) as Dictionary).get(int(_board().you.get("seat", -1)), {})
		if not seen.is_empty():
			lib.text = "%s ▲ %s" % [str(player["library"]), str(seen.get("name", "?")).left(18)]
	## How many cards in hand; the rival's can be looked at while a card makes them play with it revealed.
	var held: Control = pile_labels["%s_hand" % who]
	held.set("text", str((player.get("hand", []) as Array).size()))
	if held is Button:
		## (a single card may have to stay revealed: Firestorm Phoenix)
		(held as Button).disabled = not bool(player.get("hand_public", false)) and not (who == "rival" and (player.get("hand", []) as Array).any(func(c: Variant) -> bool:
			return c is Dictionary and bool((c as Dictionary).get("held_open", false))))
		held.tooltip_text = "Look at the rival's hand (they play with it revealed)" if bool(player.get("hand_public", false)) else "Cards in the rival's hand"
	## A star and gold on a pile that has a card you can play right now (flashback, "you may play that card this turn").
	for key in ["graveyard", "exile"]:
		var pile_btn: Control = pile_labels["%s_%s" % [who, key]]
		var ready_now: bool = (player.get(key + "_cards", []) as Array).any(func(c) -> bool: return bool((c as Dictionary).get("playable", false)))
		pile_btn.set("text", ("★ %s" if ready_now else "%s") % str(player[key]))
		if pile_btn is Button:
			for look in ["font_color", "font_hover_color"]:
				if ready_now:
					pile_btn.add_theme_color_override(look, PLAYABLE_GOLD)
				else:
					pile_btn.remove_theme_color_override(look)
	var cmd_node = pile_labels["%s_command" % who]
	if cmd_node is Button:
		(cmd_node as Button).text = _short_cmd(player)
	else:
		cmd_node.text = _short_cmd(player)

func _set_selected(card_id: String) -> void:
	if session != null:
		session.selected_id = card_id
		## A guest's stand-in session has no engine: rebuilding its view would replace the host's board with an empty one
		## (everything then reads "your turn, Main 1"). The view comes from the host (see _sync_guest).
		if not _is_guest():
			session.rebuild_view()


func _on_select(card_id: String) -> void:
	## Choosing a target: a click on a glowing card picks it (the same answer as picking it in the list).
	if not _targeting.is_empty():
		if _targeting.has(card_id):
			_on_choice_picked(int(card_id), "target")
		else:
			_set_status("That isn't a legal target. Click a glowing card, pick from the list, or Cancel.")
		return
	if _override_card_clicked(card_id):
		return
	if _in_blocking_mode():
		_on_block_click(card_id)
		return
	if _in_attack_mode():
		## Attackers are chosen by double-click (see _on_card_double_click); a single click only selects, or aims at a planeswalker or battle.
		if _can_aim_at(card_id):
			_set_selected(card_id)
			_on_aim_click(card_id)
			return
		_set_selected(card_id)
		_refresh()
		return
	_set_selected(card_id)
	_refresh()


func _is_guest() -> bool:
	var app := get_node_or_null("/root/AppState")
	return app != null and app.is_mp_client()


func _in_blocking_mode() -> bool:
	if _is_guest():
		var v = _board()
		return v != null and bool(v.blocks_for_you)
	return session != null and session.awaiting_blocks


func _in_attack_mode() -> bool:
	if _is_guest():
		return _guest_attack
	return session != null and session.choosing_attackers


## Attack mode: click a creature to add or remove it from the attack.
func _on_attack_click(card_id: String) -> void:
	var v = session.view
	var card: Dictionary = v.find_card(card_id)
	if card.is_empty() or not _card_in(v.you.get("creatures", []), card_id):
		_set_status("Pick your own creatures to attack with.")
		return
	var nm := str(card.get("name", "That creature"))
	if _pending_attackers.has(card_id):
		_pending_attackers.erase(card_id)
		_set_status("%s stays home." % nm)
		_refresh()
		return
	if not bool(card.get("ready_to_attack", false)):
		if bool(card.get("summoning_sick", false)):
			_set_status("%s has summoning sickness — it can attack on your next turn." % nm)
		elif bool(card.get("tapped", false)):
			_set_status("%s is tapped." % nm)
		else:
			_set_status("%s can't attack." % nm)
		return
	_pending_attackers.append(card_id)
	_attack_aims.erase(card_id)
	_set_status("%s will attack. Click the rival (top right) to send %d attacker(s)%s, or pick more creatures." % [nm, _pending_attackers.size(), _aim_hint()])
	_refresh()


## ", or a planeswalker to attack it" when there is one to attack
func _aim_hint() -> String:
	var v = _board()
	if v == null or (v.attackable as Array).is_empty():
		return ""
	var card: Dictionary = v.find_card(str(v.attackable[0]))
	return ", or click %s to attack that" % (str(card.get("name", "a planeswalker")) if (v.attackable as Array).size() == 1 else "a planeswalker or battle")


func _confirm_attack() -> void:
	var ids: Array = []
	var at := {}
	for cid in _pending_attackers:
		ids.append(int(cid))
		if _attack_aims.has(str(cid)):
			at[int(cid)] = int(_attack_aims[str(cid)])
	_attack_aims.clear()
	if _is_guest():
		## The host plays the combat out; the new board comes back as a view.
		_client_net("attack_with", {"ids": ids, "at": at})
		_pending_attackers.clear()
		_guest_attack = false
		_set_status("No attack." if ids.is_empty() else "Attacking with %d creature(s)…" % ids.size())
		return
	var life_bot := int(session.view.rival.get("life", 40))
	var r: SubmitResult = session.attack_with(ids, at)
	_pending_attackers.clear()
	if not r.ok:
		_set_status(r.error)
		_refresh()
		return
	if not ids.is_empty():
		_tap_sfx("hit")
	_refresh()
	var dealt := life_bot - int(session.view.rival.get("life", 40))
	if ids.is_empty():
		_set_status("No attack. " + str(session.view.prompt))
	elif dealt > 0:
		_set_status("Attack dealt %d damage. %s" % [dealt, str(session.view.prompt)])
	else:
		_set_status("Attack done. " + str(session.view.prompt))


## Border for a creature in combat, or null when it should use the normal border.
func _combat_border(card: Dictionary) -> Variant:
	var cid := str(card.get("id", ""))
	if cid == "":
		return null
	if cid == _block_pick:
		return GOLD
	if _pending_attackers.has(cid):
		return ATTACK_RED
	if _can_aim_at(cid):
		return ATTACK_RED if _pending_attackers.any(func(c: Variant) -> bool: return str(_attack_aims.get(str(c), "")) == cid) else GOLD
	for group in _pending_blocks.values():
		if (group as Array).has(cid):
			return BLOCK_BLUE
	if str(card.get("blocking", "")) != "":
		return BLOCK_BLUE
	if bool(card.get("attacking", false)):
		return ATTACK_RED
	return null


## Blocking mode: click your creature, then the attacker it blocks. Click an assigned
## blocker again to take it back. (When a card lets you choose how the rival's creatures block, theirs are the blockers and yours the attackers.)
func _on_block_click(card_id: String) -> void:
	var v = _board()
	var theirs: bool = bool(v.block_boss_you)
	var side: Dictionary = v.rival if theirs else v.you
	var across: Dictionary = v.you if theirs else v.rival
	var card: Dictionary = v.find_card(card_id)
	if card.is_empty():
		return
	var nm := str(card.get("name", "That creature"))
	if _card_in(side.get("creatures", []), card_id):
		if bool(card.get("tapped", false)):
			_set_status("%s is tapped and can't block." % nm)
			return
		if _unassign_blocker(card_id):
			_block_pick = ""
			_set_status("%s won't block." % nm)
		elif _block_pick == card_id:
			_block_pick = ""
			_set_status(str(v.prompt))
		else:
			_block_pick = card_id
			_set_status("Now click the attacker %s should block." % nm)
		_refresh()
		return
	if _card_in(across.get("creatures", []), card_id) and bool(card.get("attacking", false)):
		if _block_pick == "":
			_set_status("Click one of %s untapped creatures first, then %s." % ["your rival's" if theirs else "your", nm])
			return
		var blocker: Dictionary = v.find_card(_block_pick)
		var blocker_name := str(blocker.get("name", "Your creature"))
		if session.engine != null and not session.engine.can_block_attacker(int(_block_pick), int(card_id)):
			_set_status("%s can't block %s (it may need flying or reach)." % [blocker_name, nm])
			return
		_unassign_blocker(_block_pick)
		var group: Array = _pending_blocks.get(card_id, [])
		group.append(_block_pick)
		_pending_blocks[card_id] = group
		_block_pick = ""
		_set_status("%s blocks %s. Pick another, or Confirm blocks." % [blocker_name, nm])
		_refresh()
		return
	_set_status("Blocking: click one of %s creatures, then an attacking creature." % ("your rival's" if theirs else "your"))


func _card_in(pile: Array, card_id: String) -> bool:
	for c in pile:
		if str(c.get("id", "")) == card_id:
			return true
	return false


## Removes card_id from any pending block. Returns true if it was assigned.
func _unassign_blocker(card_id: String) -> bool:
	for aid in _pending_blocks.keys():
		var group: Array = _pending_blocks[aid]
		if group.has(card_id):
			group.erase(card_id)
			if group.is_empty():
				_pending_blocks.erase(aid)
			return true
	return false


func _confirm_blocks() -> void:
	var life_you := int(session.view.you.get("life", 40))
	var payload := {}
	for aid in _pending_blocks.keys():
		var ids: Array = []
		for bid in _pending_blocks[aid]:
			ids.append(int(bid))
		payload[int(aid)] = ids
	if _is_guest():
		_client_net("blocks", {"blocks": payload})
		_pending_blocks.clear()
		_block_pick = ""
		_set_status("Blocks declared.")
		return
	var r: SubmitResult = session.declare_blocks(payload)
	if not r.ok:
		if r.error == "menace needs two blockers":
			_set_status("An attacker has menace — block it with two or more creatures, or not at all.")
		else:
			_set_status("Can't block like that: %s" % r.error)
		_refresh()
		return
	_pending_blocks.clear()
	_block_pick = ""
	_tap_sfx("hit")
	_refresh()
	var lost := life_you - int(session.view.you.get("life", 40))
	var msg := str(session.view.prompt)
	if session.pending_draw_anim:
		msg = "Your turn — click your deck to draw."
	if lost > 0:
		msg = "You lost %d life. " % lost + msg
	_set_status(msg)

func _zone_anchor(zone: String) -> Vector2:
	if not you_zones.has(zone):
		return get_viewport_rect().size * 0.5
	var node: Control = you_zones[zone]
	return node.get_global_rect().get_center() - Vector2(24, 34)

func _fly_card(card: Dictionary, from_pos: Vector2, to_pos: Vector2, done: Callable) -> void:
	var flyer := TextureRect.new()
	flyer.mouse_filter = Control.MOUSE_FILTER_IGNORE
	flyer.z_index = 70
	flyer.custom_minimum_size = Vector2(80, 112)
	flyer.size = Vector2(80, 112)
	flyer.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	flyer.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var cat := _catalog()
	var tex: Texture2D = cat.texture_for(card, "small") if cat else null
	if tex:
		flyer.texture = tex
	else:
		var dummy := ColorRect.new()
		dummy.color = card.get("color", Color(0.45, 0.16, 0.08, 0.95))
		dummy.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dummy.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flyer.add_child(dummy)
		var nm := Label.new()
		nm.text = str(card.get("name", "?"))
		nm.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		nm.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		nm.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		nm.add_theme_font_size_override("font_size", 12)
		nm.add_theme_color_override("font_color", Color(0.95, 0.93, 0.88))
		nm.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		nm.mouse_filter = Control.MOUSE_FILTER_IGNORE
		flyer.add_child(nm)
	flyer.global_position = from_pos
	add_child(flyer)
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_CUBIC).set_ease(Tween.EASE_OUT)
	tw.tween_property(flyer, "global_position", to_pos, 0.34)
	tw.parallel().tween_property(flyer, "scale", Vector2(0.62, 0.62), 0.34)
	tw.tween_callback(func() -> void:
		flyer.queue_free()
		done.call()
	)

func _on_hand_card(card_id: String) -> void:
	if not _targeting.is_empty():
		_set_status("Choose a target first (click a glowing card or pick from the list), or Cancel.")
		return
	if _override_card_clicked(card_id):
		return
	_engine_play_card(card_id)


func _engine_play_card(card_id: String) -> void:
	var b = _board()
	var before: Dictionary = b.find_card(card_id) if b != null else {}
	var play_zone := str(before.get("zone", "hand"))
	var play_kind := str(before.get("kind", ""))
	if _is_guest() and (play_kind != "land" or bool(before.get("two_faces", false))) and (play_zone == "hand" or play_zone == "command" or play_zone == "battlefield"):
		_client_net("menu", {"id": int(card_id)})
		return
	if _client_net("play", {id = int(card_id), zone = play_zone, kind = play_kind}):
		return
	if session == null or session.view == null:
		return
	if session.match_start == GameSession.MatchStart.PUT_BACK:
		session.put_back_card(int(card_id))
		_refresh()
		return
	if not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	if before.is_empty():
		before = session.view.find_card(card_id)
	if before.is_empty():
		_set_status("Nothing selected.")
		return
	_set_selected(card_id)
	var oid := int(card_id)
	var from_pos := get_global_mouse_position() - Vector2(40, 56)
	var zone := str(before.get("zone", "hand"))
	var is_land := str(before.get("kind", "")) == "land"
	var r: SubmitResult
	## Clicked in the upkeep or draw step: go to the main phase first, so the click just works.
	if zone == "hand" or zone == "command":
		session.settle_for(oid)
		if session.draw_waiting() or session.engine.state.mode == EngineEnums.EngineMode.AWAITING_DECISION:
			_refresh()
			_say_big(session.plain_error("illegal timing", oid))
			return
	## More than one way to cast it, or something besides casting to do with it: let the player pick.
	if (not is_land or bool(before.get("two_faces", false))) and (zone == "hand" or zone == "command" or zone == "battlefield"):
		var menu: Array = session.card_menu(oid)
		var plain_only: bool = menu.size() == 1 and str((menu[0] as Dictionary).kind) == "cast" and (menu[0] as Dictionary).extra.is_empty()
		## (an ability that can't be used right now is listed greyed out with the reason, so a menu with one is shown)
		var one_usable: bool = menu.size() == 1 and not bool((menu[0] as Dictionary).get("disabled", false))
		if menu.size() > 1 or (menu.size() == 1 and not plain_only and zone != "battlefield") or (zone == "battlefield" and menu.size() == 1 and not one_usable):
			_open_card_menu(oid, menu, str(before.get("name", "Card")), "Choose how to play it" if session.can_use(oid) else "Nothing can be used right now")
			return
		if zone == "battlefield" and one_usable:
			r = session.run_card_entry(oid, menu[0])
			_refresh()
			_set_status(r.error if not r.ok else "Done.")
			return
	if zone == "battlefield":
		r = session.activate_auto(oid)
	elif is_land and zone == "hand":
		r = session.play_land(oid)
	else:
		r = session.cast_auto(session.you_seat, oid)
	if r.ok and session.target_pending:
		_refresh()
		return
	var msg: String = session.plain_error(r.error, oid) if not r.ok else _play_ok_message(before, zone, is_land)
	if r.ok:
		_tap_sfx("card")
		var to_pos := _zone_anchor("Lands" if is_land else "Creatures")
		_fly_card(before, from_pos, to_pos, func() -> void:
			_refresh()
			_set_status(msg)
		)
		return
	_refresh()
	_say_big(msg)


## Something you tried didn't work: said in the middle of the table for a few seconds, where it can't be missed.
func _say_big(text: String) -> void:
	_set_status(text)
	if text == "":
		return
	if _big_note == null:
		_big_note = Label.new()
		_big_note.z_index = 90
		_big_note.mouse_filter = Control.MOUSE_FILTER_IGNORE
		_big_note.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		_big_note.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		_big_note.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		_big_note.add_theme_font_size_override("font_size", 22)
		_big_note.add_theme_color_override("font_color", Color(1, 0.95, 0.78))
		var box := StyleBoxFlat.new()
		box.bg_color = Color(0.06, 0.05, 0.04, 0.94)
		box.border_color = GOLD
		box.set_border_width_all(2)
		box.set_corner_radius_all(10)
		box.set_content_margin_all(16)
		_big_note.add_theme_stylebox_override("normal", box)
		_big_note.anchor_left = 0.2
		_big_note.anchor_right = 0.7
		_big_note.anchor_top = 0.4
		_big_note.anchor_bottom = 0.4
		_big_note.grow_vertical = Control.GROW_DIRECTION_BOTH
		add_child(_big_note)
	_big_note.text = text
	_big_note.modulate.a = 1.0
	_big_note.visible = true
	if _big_note_fade != null:
		_big_note_fade.kill()
	_big_note_fade = create_tween()
	_big_note_fade.tween_interval(4.0)
	_big_note_fade.tween_property(_big_note, "modulate:a", 0.0, 0.6)
	_big_note_fade.tween_callback(_big_note.hide)


func _play_ok_message(before: Dictionary, zone: String, is_land: bool) -> String:
	var nm := str(before.get("name", "card"))
	if zone == "battlefield":
		return "Activated %s." % nm
	if is_land:
		return "Played %s." % nm
	if zone == "command":
		return "Cast commander %s." % nm if not nm.begins_with("Emblem") else "Used %s." % nm
	return "Cast %s." % nm


func _paint_match_buttons() -> void:
	if session == null or session.view == null:
		return
	var v = session.view
	if all_defend_btn:
		all_defend_btn.disabled = not _in_blocking_mode()
	if all_attack_btn:
		all_attack_btn.disabled = _in_blocking_mode() or not (bool(v.can_attack) or _in_attack_mode()) or not session.can_play()
	if _in_blocking_mode():
		if attack_btn:
			attack_btn.disabled = false
			attack_btn.text = "Confirm blocks" if not _pending_blocks.is_empty() else "No blocks"
			attack_btn.tooltip_text = "Lock in your blockers. Click your creature, then the attacker, to assign one."
		if pass_btn:
			pass_btn.disabled = true
	elif _in_attack_mode():
		if attack_btn:
			attack_btn.disabled = false
			attack_btn.text = ("Attack (%d)" % _pending_attackers.size()) if not _pending_attackers.is_empty() else "No attack"
			attack_btn.tooltip_text = "Send the creatures you picked. Click a creature to add or remove it."
		if pass_btn:
			pass_btn.disabled = true
	else:
		if attack_btn:
			attack_btn.text = "Attack"
			attack_btn.disabled = not bool(v.can_attack) or not session.can_play()
			attack_btn.tooltip_text = "Go to combat and choose which creatures attack."
		if pass_btn:
			pass_btn.disabled = not session.can_play()
			pass_btn.text = _next_phase_label(v)
	if declare_btn:
		var dsel: Dictionary = v.find_card(str(v.selected_id))
		var mine_creature: bool = not dsel.is_empty() and _card_in(v.you.get("creatures", []), str(dsel.get("id", "")))
		declare_btn.visible = mine_creature and bool(v.active_is_you) and not _in_blocking_mode()
		if declare_btn.visible:
			var ready: bool = bool(dsel.get("ready_to_attack", false)) and session.can_play() and not session.draw_waiting()
			declare_btn.disabled = not ready
			declare_btn.text = "Attack with this ⚔" if ready else ("Summoning sick" if bool(dsel.get("summoning_sick", false)) else "Can't attack now")
	if play_btn:
		var sel: Dictionary = v.find_card(str(v.selected_id))
		var zone := str(sel.get("zone", ""))
		if zone == "command":
			play_btn.text = "Cast commander"
		elif zone == "battlefield":
			play_btn.text = "Activate"
		elif str(sel.get("kind", "")) == "land":
			play_btn.text = "Play land"
		elif not sel.is_empty():
			play_btn.text = "Cast selected"
		else:
			play_btn.text = "Play selected"


func _on_attack() -> void:
	if _mp_wait():
		return
	if _is_guest():
		if _in_blocking_mode():
			_confirm_blocks()
			return
		if _guest_attack:
			_confirm_attack()
			return
		var gv = _board()
		if gv == null or not bool(gv.can_attack):
			_set_status("None of your creatures can attack right now.")
			return
		_guest_attack = true
		_pending_attackers.clear()
		_set_status("Declare attackers: click your creatures, then click the rival (top right). Press Attack with none picked to skip combat.")
		_refresh()
		return
	if session == null:
		return
	if _in_blocking_mode():
		_confirm_blocks()
		return
	if _in_attack_mode():
		_confirm_attack()
		return
	if not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	_pending_attackers.clear()
	var r: SubmitResult = session.begin_attack()
	_refresh()
	if not r.ok:
		_set_status(r.error)
		return
	_set_status(str(session.view.prompt))


## "All attack": every creature that can attack goes, without picking them one by one.
func _on_all_attack() -> void:
	if _mp_wait():
		return
	if _is_guest():
		var gv = _board()
		if gv == null or not bool(gv.can_attack):
			_set_status("None of your creatures can attack right now.")
			return
		_pending_attackers.clear()
		_guest_attack = false
		if _client_net("attack"):
			_set_status("Attacking with everything that can…")
		return
	if session == null or session.view == null or _in_blocking_mode():
		return
	if not _in_attack_mode():
		if not session.can_play():
			_set_status("Keep or Mulligan first.")
			return
		_pending_attackers.clear()
		var r: SubmitResult = session.begin_attack()
		_refresh()
		if not r.ok:
			_set_status(r.error)
			return
	_pending_attackers.clear()
	for c in session.view.you.get("creatures", []):
		if bool((c as Dictionary).get("ready_to_attack", false)):
			_pending_attackers.append(str((c as Dictionary).get("id", "")))
	if _pending_attackers.is_empty():
		_set_status("No creature can attack right now.")
		_refresh()
		return
	_confirm_attack()


## "All defend": the engine's blocking plan for you: good blocks first, gang blocks on big attackers, chump blocks only to survive.
func _on_all_defend() -> void:
	if _mp_wait() or not _in_blocking_mode():
		return
	if _is_guest():
		_pending_blocks.clear()
		_block_pick = ""
		if _client_net("defend_all"):
			_set_status("Blocking as well as you can…")
		return
	if session == null or session.engine == null:
		return
	var plan: Dictionary = AiBlocks.plan(session.engine, session.you_seat)
	_pending_blocks.clear()
	_block_pick = ""
	for aid in plan.keys():
		var ids: Array = []
		for bid in plan[aid]:
			ids.append(str(bid))
		_pending_blocks[str(aid)] = ids
	_confirm_blocks()


## "Main 1" / "Main 2" in the turn bar: goes there when it is the next part of the turn, else says what comes first.
func _on_main_chip(key: String) -> void:
	if session == null or session.view == null:
		return
	var v = session.view
	var track := str(v.turn_track)
	if not bool(v.active_is_you):
		_say_big("It's the rival's turn.")
	elif track == key:
		_say_big("You're already there: play cards with a gold border.")
	elif key == "main1" and track in ["upkeep", "draw"]:
		if session.draw_waiting():
			_say_big("Draw your card first: click your deck (bottom right).")
		else:
			_on_next_phase()
	elif key == "main1":
		_say_big("Main 1 is over this turn.")
	elif track == "combat" or (track == "main1" and not bool(v.can_attack)):
		_on_next_phase()
	elif track == "main1":
		_say_big("Main 2 comes after combat. Press Attack first (you can attack with nothing).")
	else:
		_say_big("Main 1 comes first: press the green button." if track in ["upkeep", "draw"] else "Main 2 is over this turn.")


## The green button: step to the next part of the turn.
func _on_next_phase() -> void:
	if _mp_wait():
		return
	if session == null or session.view == null:
		_on_next_stage()
		return
	if _client_net("pass"):
		return
	if not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	if _in_blocking_mode():
		_on_next_stage()
		return
	if _in_attack_mode():
		_confirm_attack()
		return
	var v = session.view
	## Something is still waiting to happen: that comes first (the button says "Go on").
	if bool(v.active_is_you) and bool(v.your_priority) and not v.stack.is_empty():
		_on_next_stage()
		return
	if bool(v.active_is_you) and not session.draw_waiting() and str(v.turn_track) == "main1" and bool(v.can_attack):
		_on_attack()
		return
	if bool(v.active_is_you) and str(v.turn_track) == "end":
		## Past the end step comes the rival's turn, which End turn plays out.
		_on_end_turn()
		return
	_on_next_stage()


func _next_phase_label(v) -> String:
	## Holding priority with something on the stack (online): the button passes it.
	if bool(v.your_priority) and not v.stack.is_empty() and app_is_mp():
		return "Pass priority ▶"
	if not bool(v.active_is_you):
		return "Go on ▶" if bool(v.your_priority) and not v.stack.is_empty() else "Rival's turn"
	if session.draw_waiting():
		return "Draw card ▶"
	if bool(v.your_priority) and not v.stack.is_empty() and str(v.turn_track) not in ["upkeep", "draw"]:
		return "Go on ▶"
	match str(v.turn_track):
		"upkeep":
			return "Draw ▶"
		"draw":
			return "Main 1 ▶"
		"main1":
			return "Combat ▶" if bool(v.can_attack) else "Main 2 ▶"
		"combat":
			return "Main 2 ▶"
		"main2":
			return "End step ▶"
	return "Next turn ▶"


func _on_next_stage() -> void:
	if _mp_wait():
		return
	if _client_net("pass"):
		return
	if _in_blocking_mode():
		_set_status("Choose your blockers, then Confirm blocks (or No blocks).")
		return
	if _in_attack_mode():
		_set_status("Pick attackers, then press Attack — or press it with none picked to skip combat.")
		return
	if session == null or not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	if session.draw_waiting():
		_on_click_library()
		return
	session.pass_to_next_part()
	_refresh()
	if session.engine != null and session.engine.is_over():
		_set_status("Game over.")
	else:
		_set_status(str(session.view.prompt))

func _client_net(kind: String, payload: Dictionary = {}) -> bool:

	var app := get_node_or_null("/root/AppState")
	if app != null and app.is_mp_client():
		var net := get_node_or_null("/root/GameNet")
		if net:
			net.send_action(kind, payload)
		return true
	return false


func _on_end_turn() -> void:
	if _mp_wait():
		return
	if _client_net("end_turn"):
		return
	if session == null:
		return
	if not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	if _in_blocking_mode():
		_set_status("Choose your blockers, then Confirm blocks (or No blocks).")
		return
	if session.draw_waiting():
		_set_status("Draw first — click your deck.")
		return
	_pending_attackers.clear()
	var life_you := int(session.view.you.get("life", 40))
	var life_bot := int(session.view.rival.get("life", 40))
	session.end_you_turn()
	_tap_sfx("mug")
	if session.awaiting_blocks:
		_pending_blocks.clear()
		_block_pick = ""
		_refresh()
		_set_status("You're being attacked! " + str(session.view.prompt))
		return
	_refresh()
	var you_lost: int = life_you - int(session.view.you.get("life", 40))
	var bot_lost: int = life_bot - int(session.view.rival.get("life", 40))
	if session.engine.is_over():
		_set_status(str(session.view.prompt))
	elif session.pending_draw_anim:
		var msg := "Your turn — click your deck to draw."
		if you_lost > 0:
			msg = "You lost %d life. " % you_lost + msg
		_set_status(msg)
	else:
		var msg2 := str(session.view.prompt)
		if you_lost > 0:
			msg2 += " You lost %d life." % you_lost
		if bot_lost > 0:
			msg2 += " %s lost %d life." % [_rival_name(), bot_lost]
		_set_status(msg2)

func _on_click_library() -> void:
	if session == null or not session.can_play():
		_set_status("Keep or Mulligan first.")
		return
	if not session.pending_draw_anim:
		## "You may play lands / cast creature spells from the top of your library." (Courser of Kruphix, Elven Chorus)
		var top_entries: Array = session.zone_menu(EngineEnums.ZoneId.LIBRARY)
		if not top_entries.is_empty():
			_open_card_menu(0, top_entries, "Play from the top of your library")
			return
		_set_status("You have already drawn this turn.")
		return
	## Online guest: the host takes the card (and asks about dredge); the new hand comes back in the view.
	if _client_net("draw"):
		_set_status("Drawing…")
		return
	var drawn: Dictionary = session.ack_draw()
	if drawn.is_empty():
		_refresh()
		_set_status("No card to draw.")
		return
	_tap_sfx("draw")
	_show_draw_preview(drawn)
	var from_pos := Vector2(size.x - 250, size.y - 110)
	if deck_btn:
		from_pos = deck_btn.get_global_rect().position
	var to_pos := Vector2(size.x * 0.35, size.y - 140)
	if hand_row:
		to_pos = hand_row.get_global_rect().get_center() - Vector2(40, 56)
	_fly_card(drawn, from_pos, to_pos, func() -> void:
		_hide_draw_preview()
		_refresh()
		_set_status("Drew %s. Library %d." % [str(drawn.get("name", "a card")), int(session.view.you["library"])])
	)

func _paint_library_btn() -> void:
	if you_library_btn == null:
		return
	var need := _waiting_for_draw()
	var st := StyleBoxFlat.new()
	st.set_corner_radius_all(4)
	st.bg_color = TURN_GREEN.darkened(0.25) if need else Color(0.16, 0.17, 0.18)
	you_library_btn.add_theme_stylebox_override("normal", st)
	you_library_btn.add_theme_color_override("font_color", Color(0.05, 0.12, 0.05) if need else INK)
	you_library_btn.tooltip_text = "Click to draw" if need else "Your library"

func _on_click_command() -> void:
	if session == null or session.view == null:
		return
	var cmds: Array = (session.view.you.get("command", []) as Array).filter(func(c: Dictionary) -> bool: return not bool(c.get("emblem", false)))
	if cmds.is_empty():
		_set_status("Command zone is empty.")
		return
	_set_selected(str(cmds[0].get("id", "")))
	_refresh()
	_set_status("Selected commander. Play selected to cast.")


func _on_activate() -> void:
	if session == null:
		return
	var sid: String = str(session.selected_id)
	if sid == "":
		_set_status("Select a card first.")
		return
	_engine_play_card(sid)

func _tap_sfx(kind: String) -> void:
	if sfx == null or sfx.muted:
		return
	match kind:
		"card":
			sfx.play_card()
		"hit":
			sfx.play_hit()
		"draw":
			sfx.play_draw()
		"mug":
			sfx.play_mug()
		"dice":
			sfx.play_dice()

## Music volume bar for the header (0-100%, default 70%).

## Shows "⚔ 12/21 Krenko" under a life total once that player has taken commander damage.
func _paint_cmdr_damage(label: Label, player: Dictionary) -> void:
	if label == null:
		return
	var hits: Array = player.get("cmdr_damage", [])
	if hits.is_empty():
		label.visible = false
		return
	var need := int(player.get("cmdr_need", 21))
	var worst: Dictionary = hits[0]
	var lines: PackedStringArray = []
	for h in hits:
		if int(h.amount) > int(worst.amount):
			worst = h
		lines.append("%s: %d/%d" % [str(h.name), int(h.amount), need])
	var n := str(worst.name)
	var cut := n.find(",")
	label.text = "⚔ %d/%d %s" % [int(worst.amount), need, n.substr(0, cut) if cut > 0 else n]
	label.tooltip_text = "Commander damage taken — " + ", ".join(lines) + ". %d from one commander loses the game." % need
	label.add_theme_color_override("font_color", ATTACK_RED if int(worst.amount) >= need - 6 else MUTED)
	label.visible = true


func _paint_life(label: Label, life: int) -> void:
	if label == null:
		return
	label.text = str(life)
	var low := Color(0.86, 0.22, 0.18)
	label.add_theme_color_override("font_color", low if life < 10 else GOLD)


## Marks a key as used so nothing else acts on it (when the table is on screen).
func _handled() -> void:
	var vp := get_viewport()
	if vp != null:
		vp.set_input_as_handled()


func _unhandled_input(event: InputEvent) -> void:
	if not (event is InputEventKey):
		return
	var key := event as InputEventKey
	if not key.pressed or key.echo:
		return
	## (keys typed into the chat box never get here: the text field takes them first)
	if key.keycode >= KEY_1 and key.keycode <= KEY_9 and not key.ctrl_pressed and not key.alt_pressed:
		## The number keys pick on an open choice screen (targets, decisions, a card's menu).
		if _choice_dialog != null and _choice_dialog.pick_number(key.keycode - KEY_1):
			_handled()
		return
	if key.keycode == KEY_SPACE:
		_on_next_stage()
		_handled()
	elif key.keycode == KEY_ENTER or key.keycode == KEY_KP_ENTER:
		_on_end_turn()
		_handled()
	elif key.keycode == KEY_F8:
		_on_report_bug()
		_handled()
	elif key.keycode == KEY_ESCAPE:
		## One thing at a time: the inspector, the shortcut list, the open choice (if it can be cancelled), an Override, attackers.
		if _close_inspector():
			pass
		elif _shortcut_help != null:
			_toggle_shortcut_help()
		elif _choice_dialog != null and _choice_dialog.press_cancel():
			pass
		elif not _override_op.is_empty():
			_override_disarm()
		elif _in_attack_mode() and not _pending_attackers.is_empty():
			_pending_attackers.clear()
			_set_status("Attackers cleared.")
			_refresh()
		else:
			return
		_handled()
	elif key.keycode == KEY_A and not key.ctrl_pressed:
		_on_attack()
		_handled()
	elif key.keycode == KEY_I and not key.ctrl_pressed:
		_inspect(str(_board().selected_id) if _board() != null else "")
		_handled()
	elif key.keycode == KEY_F1:
		_toggle_shortcut_help()
		_handled()
	elif key.keycode == KEY_F3 and DEBUG_MATCH:
		_show_debug = not _show_debug
		if debug_label:
			debug_label.visible = _show_debug
		_refresh_debug()
		_handled()

func _on_dice() -> void:
	if dice_overlay:
		dice_overlay.visible = true

func _hide_dice() -> void:
	if dice_overlay:
		dice_overlay.visible = false

func _build_dice_tray() -> void:
	dice_overlay = ColorRect.new()
	dice_overlay.color = Color(0.02, 0.03, 0.03, 0.72)
	dice_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dice_overlay.visible = false
	dice_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	dice_overlay.z_index = 100
	dice_overlay.z_as_relative = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	dice_overlay.add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.set_corner_radius_all(12)
	st.set_border_width_all(2)
	st.border_color = GOLD.darkened(0.2)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 16
	st.content_margin_bottom = 16
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 12)
	var title := Label.new()
	title.text = "Dice"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 22)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	var hint := Label.new()
	hint.text = "Click a die to roll it."
	hint.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	hint.add_theme_color_override("font_color", MUTED)
	col.add_child(hint)
	var row := HBoxContainer.new()
	row.alignment = BoxContainer.ALIGNMENT_CENTER
	row.add_theme_constant_override("separation", 10)
	var colors: Array[Color] = [
		Color(0.25, 0.55, 0.48),
		Color(0.85, 0.82, 0.72),
		Color(0.72, 0.22, 0.18),
		Color(0.12, 0.12, 0.14),
		Color(0.42, 0.28, 0.62),
		Color(0.82, 0.58, 0.16),
	]
	var sides_list: Array[int] = [4, 6, 8, 10, 12, 20]
	for i in sides_list.size():
		row.add_child(_make_die_button(sides_list[i], colors[i]))
	col.add_child(row)
	var close := Button.new()
	close.text = "Close"
	close.custom_minimum_size = Vector2(120, 32)
	close.pressed.connect(_hide_dice)
	col.add_child(close)
	panel.add_child(col)
	center.add_child(panel)
	add_child(dice_overlay)

func _make_die_button(sides: int, color: Color) -> Button:
	var b := Button.new()
	b.text = "d%d\n-" % sides
	b.custom_minimum_size = Vector2(72, 72)
	b.add_theme_font_size_override("font_size", 16)
	var st := StyleBoxFlat.new()
	st.bg_color = color
	st.set_corner_radius_all(10)
	st.set_border_width_all(2)
	st.border_color = Color(1, 1, 1, 0.35)
	b.add_theme_stylebox_override("normal", st)
	b.add_theme_stylebox_override("hover", st)
	var ink := Color(0.08, 0.08, 0.08) if color.get_luminance() > 0.45 else Color(0.95, 0.95, 0.92)
	b.add_theme_color_override("font_color", ink)
	b.pressed.connect(_roll_die.bind(sides, b))
	return b

func _roll_die(sides: int, btn: Button) -> void:
	if bool(_dice_busy.get(sides, false)):
		return
	_dice_busy[sides] = true
	_tap_sfx("dice")
	btn.pivot_offset = btn.size * 0.5
	if btn.pivot_offset == Vector2.ZERO:
		btn.pivot_offset = Vector2(36, 36)
	var rng := RandomNumberGenerator.new()
	rng.randomize()
	var tw := create_tween()
	tw.set_trans(Tween.TRANS_QUAD).set_ease(Tween.EASE_OUT)
	tw.tween_property(btn, "rotation_degrees", btn.rotation_degrees + 420.0 + rng.randf() * 180.0, 0.55)
	tw.parallel().tween_property(btn, "scale", Vector2(1.18, 1.18), 0.16)
	tw.tween_property(btn, "scale", Vector2.ONE, 0.22)
	var flicker := create_tween()
	for _i in 11:
		var face := rng.randi_range(1, sides)
		flicker.tween_callback(_set_die_face.bind(btn, sides, face))
		flicker.tween_interval(0.045)
	var result := rng.randi_range(1, sides)
	flicker.tween_callback(_finish_die_roll.bind(btn, sides, result))

func _set_die_face(btn: Button, sides: int, face: int) -> void:
	btn.text = "d%d\n%d" % [sides, face]

func _finish_die_roll(btn: Button, sides: int, result: int) -> void:
	btn.text = "d%d\n%d" % [sides, result]
	btn.rotation_degrees = fmod(btn.rotation_degrees, 360.0)
	_dice_busy[sides] = false
	_set_status("Rolled a d%d: %d." % [sides, result])

func _build_draw_preview() -> void:
	draw_preview_host = CenterContainer.new()
	draw_preview_host.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	draw_preview_host.mouse_filter = Control.MOUSE_FILTER_IGNORE
	draw_preview_host.z_index = 60
	draw_preview_host.visible = false
	add_child(draw_preview_host)


func _show_draw_preview(card: Dictionary) -> void:
	if draw_preview_host == null:
		return
	for c in draw_preview_host.get_children():
		c.queue_free()
	var face := _make_card_face(card, Vector2(180, 252))
	draw_preview_host.add_child(face)
	draw_preview_host.visible = true


func _hide_draw_preview() -> void:
	if draw_preview_host:
		draw_preview_host.visible = false


func _refresh_ability_panel() -> void:
	if ability_box == null:
		return
	while ability_box.get_child_count() > 0:
		var old := ability_box.get_child(0)
		ability_box.remove_child(old)
		old.queue_free()  ## not free(): this runs from a button inside this very box, still emitting "pressed"
	if session == null or session.engine == null:
		return
	var eng: RulesEngine = session.engine
	if eng.state.mode == EngineEnums.EngineMode.AWAITING_DECISION and int(eng.state.awaiting.get("player_id", -1)) == session.you_seat:
		var dec: PlayerDecision = eng.state.pending_decision as PlayerDecision
		if dec != null:
			var prompt := Label.new()
			prompt.text = dec.prompt
			prompt.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			prompt.add_theme_font_size_override("font_size", 12)
			ability_box.add_child(prompt)
		return
	var sid := str(session.selected_id)
	if sid == "" or not sid.is_valid_int():
		return
	var obj: GameObject = eng.state.objects.get(int(sid))
	if obj == null or obj.zone != EngineEnums.ZoneId.BATTLEFIELD:
		return
	var report: Dictionary = eng.activation_report(obj.object_id)
	var rows: Array = report.get("abilities", [])
	var shown := 0
	for row in rows:
		if not (row is Dictionary):
			continue
		var info: Dictionary = row
		if not bool(info.get("can_activate", false)):
			continue
		shown += 1
		var btn := Button.new()
		var cost := str(info.get("cost", ""))
		var cond := str(info.get("condition", ""))
		btn.text = cost if cond == "" or cond == "—" else "%s  (%s)" % [cost, cond]
		btn.pressed.connect(_on_ability_button.bind(obj.object_id, str(info.get("ability_id", ""))))
		ability_box.add_child(btn)
	if shown == 0 and not rows.is_empty():
		var why := Label.new()
		why.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		why.add_theme_font_size_override("font_size", 11)
		var parts: PackedStringArray = PackedStringArray()
		for row2 in rows:
			if row2 is Dictionary:
				parts.append("%s: %s" % [str((row2 as Dictionary).get("cost", "")), str((row2 as Dictionary).get("reason", ""))])
		why.text = "\n".join(parts)
		ability_box.add_child(why)


## Pick screens: a land's optional reveal / life payment, targets, and the engine's own questions
## (hideaway, discard, surveil, colors, discover ...). Shown over the table until answered.
var _choice_dialog: ChoiceDialog = null
## Pick menu for one card's ways to cast or use it (kicker, dash, flashback, cycling, crew, turn face up ...).
var _menu_entries: Array = []
var _menu_oid: int = 0


func _open_card_menu(oid: int, entries: Array, title: String, sub: String = "") -> void:
	_close_choice()
	_menu_entries = entries
	_menu_oid = oid
	var options: Array = []
	for i in entries.size():
		var en: Dictionary = entries[i]
		options.append({"value": i, "label": str(en.label), "detail": str(en.detail), "disabled": bool(en.get("disabled", false))})
	_choice_dialog = ChoiceDialog.new()
	_choice_dialog.signature = "menu:%d:%d" % [oid, entries.size()]
	add_child(_choice_dialog)
	_choice_dialog.show_choices(title, sub, options, "Cancel")
	_choice_dialog.picked.connect(_on_menu_picked)
	_choice_dialog.cancelled.connect(func() -> void:
		_menu_entries = []
		_close_choice()
	)


func _on_menu_picked(value: Variant) -> void:
	var idx := int(value)
	var entries: Array = _menu_entries
	var oid := _menu_oid
	_menu_entries = []
	_close_choice()
	if _is_guest():
		_client_net("menu_pick", {"id": oid, "index": idx})
		return
	if session == null or idx < 0 or idx >= entries.size():
		return
	var entry: Dictionary = entries[idx]
	var target_oid := int(entry.get("object_id", oid))
	var r: SubmitResult = session.run_card_entry(target_oid, entry)
	_refresh()
	if r.ok:
		_tap_sfx("card")
	_set_status(r.error if not r.ok else "%s." % str(entry.get("label", "Done")))


func _on_click_pile(zone_id: int, title: String) -> void:
	if session == null:
		return
	var entries: Array = session.zone_menu(zone_id)
	if entries.is_empty():
		_set_status("Nothing in %s can be cast right now." % title)
		return
	_open_card_menu(0, entries, "Cast from %s" % title)


## The open pick screen for this player: the session's for the host (or a solo game), the host's view for a guest.
func _current_prompt() -> Dictionary:
	if _is_guest():
		var v = _board()
		return v.you_prompt if v != null else {}
	if session == null or session.engine == null:
		return {}
	return session.prompt_for(session.you_seat) if session.at_table(session.you_seat) else {}


var _distribute_dialog: DistributeDialog = null


func _update_prompts() -> void:
	var data: Dictionary = _current_prompt()
	var want_sig := str(data.get("sig", ""))
	var kind := str(data.get("kind", ""))
	## Dividing damage (combat, or a spell): its own screen with a counter for each thing that can take some.
	if kind != "distribute" and _distribute_dialog != null:
		_distribute_dialog.queue_free()
		_distribute_dialog = null
	if kind == "distribute":
		if _choice_dialog != null:
			_choice_dialog.queue_free()
			_choice_dialog = null
		if _distribute_dialog != null and _distribute_dialog.signature == want_sig:
			return
		if _distribute_dialog != null:
			_distribute_dialog.queue_free()
		_distribute_dialog = DistributeDialog.new()
		_distribute_dialog.signature = want_sig
		add_child(_distribute_dialog)
		_distribute_dialog.show_split(str(data.get("title", "Divide")), str(data.get("sub", "")), int(data.get("total", 0)), data.get("options", []),
			int(data.get("max_targets", 0)), data.get("default", {}), str(data.get("cancel", "Split it for me")))
		_distribute_dialog.confirmed.connect(_on_distribute_answer)
		_distribute_dialog.automatic.connect(_on_distribute_answer.bind(null))
		return
	var title := str(data.get("title", ""))
	var sub := str(data.get("sub", ""))
	var options: Array = data.get("options", [])
	var cancel_text := str(data.get("cancel", ""))
	var faces: Array = []
	## Show the cards the question is about, face up, so you can read what they do.
	for fd in data.get("faces", []):
		faces.append(_make_card_face(fd, Vector2(210, 294)))
	if want_sig == "" and not _menu_entries.is_empty():
		return
	if want_sig == "":
		if _choice_dialog != null:
			_choice_dialog.queue_free()
			_choice_dialog = null
		return
	if _choice_dialog != null and _choice_dialog.signature == want_sig:
		return
	if _choice_dialog != null:
		_choice_dialog.queue_free()
	_choice_dialog = ChoiceDialog.new()
	_choice_dialog.signature = want_sig
	## Choosing a target: the list docks at the side and the legal targets glow on the table (click one there, or in the list).
	_choice_dialog.docked = kind == "target"
	if kind == "target" and _targeting.size() > (1 if _targeting.has("targeting") else 0):
		sub = (sub + "\n" if sub != "" else "") + "Legal targets glow red on the table: click one there or here."
	if bool(data.get("any_name", false)):
		_choice_dialog.finder = _find_card_names.bind(data.get("name_filter", {}))
	add_child(_choice_dialog)
	_choice_dialog.show_choices(title, sub, options, cancel_text, faces)
	_choice_dialog.option_hovered.connect(_on_dialog_option_hover)
	_choice_dialog.option_unhovered.connect(_on_unhover_card)
	_choice_dialog.picked.connect(_on_choice_picked.bind(kind))
	_choice_dialog.cancelled.connect(_on_choice_cancelled.bind(kind))


## "Choose a card name": the cards whose name has the typed text in it, the ones that start with it first.
func _find_card_names(typed: String, filt: Dictionary) -> Array:
	const MOST := 40
	var want := typed.strip_edges().to_lower()
	var starts: Array = []
	var others: Array = []
	for n in ScryfallCatalog.cards_by_name:
		var at := str(n).find(want)
		if at >= 0:
			(starts if at == 0 else others).append(str(n))
	starts.sort()
	others.sort()
	var out: Array = []
	for n in starts + others:
		var d := CardDefinition.from_catalog_row(ScryfallCatalog.cards_by_name[n])
		if d != null and NameEffects.fits(d, filt) and not out.any(func(o: Dictionary) -> bool: return str(o["value"]) == d.name):
			out.append({"value": d.name, "label": d.name, "detail": d.type_line})
		if out.size() >= MOST:
			break
	return out


func _on_dialog_option_hover(card: Dictionary) -> void:
	if hover_wrap != null:
		hover_wrap.z_index = 120  ## above the pick screen
	_on_hover_card(card)


## The split from the dividing screen (null: let the game split it).
func _on_distribute_answer(split: Variant) -> void:
	if _distribute_dialog != null:
		_distribute_dialog.queue_free()
		_distribute_dialog = null
	if split == null:
		if _client_net("answer", {"kind": "distribute", "cancel": true}):
			return
	elif _client_net("answer", {"kind": "distribute", "value": split}):
		return
	if session == null:
		return
	session.last_error = ""
	session.answer_prompt(session.you_seat, "distribute", split)
	_refresh()
	if session.last_error != "":
		_set_status(session.last_error)


func _close_choice() -> void:
	if _choice_dialog != null:
		_choice_dialog.queue_free()
		_choice_dialog = null


func _on_choice_picked(value: Variant, kind: String) -> void:
	_close_choice()
	if _client_net("answer", {"kind": kind, "value": value}):
		return
	if session == null:
		return
	match kind:
		"land":
			var r: SubmitResult = session.answer_land(bool(value))
			_refresh()
			_set_status(r.error if not r.ok else "Land played.")
		"target":
			var r2: SubmitResult = session.choose_target(int(value))
			_refresh()
			_set_status(r2.error if not r2.ok else "Target chosen.")
		"cost":
			session.last_error = ""
			session.answer_prompt(session.you_seat, "cost", value)
			_refresh()
			_set_status(session.last_error if session.last_error != "" else "Chosen.")
		"decision":
			var dec: PlayerDecision = session.engine.state.pending_decision as PlayerDecision
			if dec != null and dec.kind == &"OPTIONAL_YES_NO":
				_on_decision_button(bool(value), null)
			else:
				_on_decision_button(true, value)


func _on_choice_cancelled(kind: String) -> void:
	_close_choice()
	if _client_net("answer", {"kind": kind, "cancel": true}):
		return
	if session == null:
		return
	match kind:
		"target":
			session.cancel_target()
			_refresh()
			_set_status("Cancelled.")
		"cost":
			session.answer_prompt(session.you_seat, "cost", null)
			_refresh()
			_set_status("Cancelled.")
		"decision":
			_on_decision_button(false, null)


func _decision_button(label: String, accept: bool, choice: Variant) -> Button:
	var btn := Button.new()
	btn.text = label
	btn.pressed.connect(func() -> void:
		_on_decision_button(accept, choice)
	)
	return btn


func _on_ability_button(object_id: int, ability_id: String) -> void:
	if session == null:
		return
	var r: SubmitResult = session.activate_ability(object_id, StringName(ability_id))
	_refresh()
	if r.ok:
		_set_status("Activated.")
	else:
		_set_status(r.error)


func _on_decision_button(accept: bool, choice: Variant) -> void:
	if session == null or session.engine == null:
		return
	var a := GameAction.new()
	a.kind = GameAction.Kind.SUBMIT_DECISION if accept else GameAction.Kind.DECLINE_DECISION
	a.player_id = session.you_seat
	if choice != null:
		a.extra = {choice = choice}
	var r: SubmitResult = session.submit(a)
	if r.ok:
		session.resolve_stack_then_yield()
	_refresh()
	if not r.ok:
		_set_status(r.error)


func _build_debug_label() -> void:
	debug_label = Label.new()
	debug_label.set_anchors_preset(Control.PRESET_TOP_LEFT)
	debug_label.offset_left = 10
	debug_label.offset_top = 52
	debug_label.offset_right = 430
	debug_label.offset_bottom = 220
	debug_label.add_theme_font_size_override("font_size", 11)
	debug_label.add_theme_color_override("font_color", Color(0.75, 0.82, 0.7, 0.9))
	debug_label.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	debug_label.mouse_filter = Control.MOUSE_FILTER_IGNORE
	debug_label.z_index = 40
	debug_label.visible = _show_debug
	add_child(debug_label)


func _refresh_debug() -> void:
	if debug_label == null or not _show_debug or session == null or session.engine == null:
		if debug_label:
			debug_label.visible = false
		return
	debug_label.visible = true
	var lines := PackedStringArray()
	lines.append("BF-%d  seed %d  state %s" % [BUILD, session.last_seed, str(session.match_start)])
	lines.append("Library remaining: %d" % session.engine.library_size(0))
	lines.append("Hand size: %d" % session.engine.hand_size(0))
	lines.append("Mulligans: %d" % session.engine.state.players[0].mulligan_count)
	for dline in session.debug_lines:
		lines.append(str(dline))
	var sid := str(session.selected_id)
	if sid.is_valid_int():
		var selected_obj: GameObject = session.engine.state.objects.get(int(sid))
		if selected_obj != null and selected_obj.zone == EngineEnums.ZoneId.BATTLEFIELD:
			var report: Dictionary = session.engine.activation_report(selected_obj.object_id)
			lines.append(str(report.get("text", "")))
	debug_label.text = "\n".join(lines)
	debug_label.offset_bottom = 560


## Before the opening hands: call heads or tails to see who goes first (CR 103.1).
func _build_coin_overlay() -> void:
	coin_overlay = ColorRect.new()
	coin_overlay.color = Color(0.02, 0.03, 0.04, 0.92)
	coin_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	coin_overlay.offset_top = 44
	coin_overlay.z_index = 90
	coin_overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	coin_overlay.add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.set_corner_radius_all(12)
	st.set_border_width_all(2)
	st.border_color = GOLD
	st.content_margin_left = 40
	st.content_margin_right = 40
	st.content_margin_top = 24
	st.content_margin_bottom = 24
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 14)
	col.alignment = BoxContainer.ALIGNMENT_CENTER
	var title := Label.new()
	title.text = "Coin flip"
	title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	title.add_theme_font_size_override("font_size", 28)
	title.add_theme_color_override("font_color", GOLD)
	col.add_child(title)
	coin_status = Label.new()
	coin_status.text = "Call it. The winner goes first."
	coin_status.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coin_status.add_theme_font_size_override("font_size", 16)
	coin_status.add_theme_color_override("font_color", MUTED)
	col.add_child(coin_status)
	var coin := PanelContainer.new()
	coin.custom_minimum_size = Vector2(150, 150)
	coin.size_flags_horizontal = SIZE_SHRINK_CENTER
	var cst := StyleBoxFlat.new()
	cst.bg_color = Color(0.86, 0.68, 0.16)
	cst.set_corner_radius_all(75)
	cst.set_border_width_all(8)
	cst.border_color = Color(1.0, 0.9, 0.5)
	coin.add_theme_stylebox_override("panel", cst)
	coin_face = Label.new()
	coin_face.text = "?"
	coin_face.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	coin_face.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
	coin_face.add_theme_font_size_override("font_size", 30)
	coin_face.add_theme_color_override("font_color", Color(0.25, 0.16, 0.02))
	coin.add_child(coin_face)
	col.add_child(coin)
	coin_call_row = HBoxContainer.new()
	coin_call_row.alignment = BoxContainer.ALIGNMENT_CENTER
	coin_call_row.add_theme_constant_override("separation", 16)
	for side in [["HEADS", true], ["TAILS", false]]:
		var b := Button.new()
		b.text = str(side[0])
		b.custom_minimum_size = Vector2(150, 46)
		b.add_theme_font_size_override("font_size", 18)
		var bst := StyleBoxFlat.new()
		bst.bg_color = TURN_GREEN.darkened(0.1)
		bst.set_corner_radius_all(8)
		b.add_theme_stylebox_override("normal", bst)
		b.add_theme_color_override("font_color", Color(0.06, 0.12, 0.05))
		b.pressed.connect(_on_coin_call.bind(bool(side[1])))
		coin_call_row.add_child(b)
	col.add_child(coin_call_row)
	coin_continue = Button.new()
	coin_continue.text = "Draw opening hands"
	coin_continue.custom_minimum_size = Vector2(240, 46)
	coin_continue.add_theme_font_size_override("font_size", 18)
	coin_continue.visible = false
	coin_continue.pressed.connect(_on_coin_continue)
	col.add_child(coin_continue)
	panel.add_child(col)
	center.add_child(panel)
	add_child(coin_overlay)


## Online coin flip: the guest calls it, the host flips it. Both screens run off the host's view.
func _refresh_coin_mp() -> void:
	var v = _board()
	var show: bool = v != null and bool(v.coin_flip)
	coin_overlay.visible = show
	if not show:
		_coin_state = 0
		return

	var rival_name := str(v.rival.get("name", "Your rival"))
	if not bool(v.flip_called):
		_coin_state = 0
		coin_face.text = "?"
		coin_continue.visible = false
		coin_call_row.visible = bool(v.caller_is_you)
		coin_status.text = "Call it. The winner goes first." if bool(v.caller_is_you) else "%s is calling the coin…" % rival_name
		return
	if _coin_state != 0:
		return
	_coin_state = 1
	coin_call_row.visible = false
	coin_continue.visible = false
	var caller := "You" if bool(v.caller_is_you) else rival_name
	coin_status.text = "%s called %s…" % [caller, "heads" if bool(v.you_called_heads) else "tails"]
	_play_coin_sound()
	var tw := create_tween()
	var delay := 0.06
	for i in 14:
		var face_text := "HEADS" if i % 2 == 0 else "TAILS"
		tw.tween_callback(func() -> void: coin_face.text = face_text)
		tw.tween_interval(delay)
		delay += 0.025
	tw.tween_callback(_coin_landed_mp)


func _coin_landed_mp() -> void:
	var v = _board()
	if v == null:
		return
	var app := get_node_or_null("/root/AppState")
	coin_face.text = "HEADS" if bool(v.coin_heads) else "TAILS"
	var rival_name := str(v.rival.get("name", "Your rival"))
	coin_status.text = ("It's %s. You go first!" if bool(v.first_is_you) else "It's %s. %s goes first.") % (["heads" if bool(v.coin_heads) else "tails"] if bool(v.first_is_you) else ["heads" if bool(v.coin_heads) else "tails", rival_name])
	_coin_state = 2
	## The host deals the opening hands a moment after the result has been shown to both players.
	if app != null and app.mp_role == "host":
		## A timer node owned by the table: it goes away with the table if the host leaves first (T-012).
		var tm := Timer.new()
		tm.one_shot = true
		tm.wait_time = 2.0
		add_child(tm)
		tm.timeout.connect(_finish_coin_mp)
		tm.start()


func _refresh_coin() -> void:
	if coin_overlay == null or session == null:
		return
	var app_c := get_node_or_null("/root/AppState")
	if app_c != null and app_c.is_mp():
		_refresh_coin_mp()
		return
	var show: bool = session.match_start == GameSession.MatchStart.COIN_FLIP
	coin_overlay.visible = show
	if not show:
		_coin_state = 0
		return
	if _coin_state == 0:
		coin_face.text = "?"
		coin_status.text = "Call it. The winner goes first."
		coin_call_row.visible = true
		coin_continue.visible = false


func _on_coin_call(heads: bool) -> void:
	if session == null or _coin_state != 0:
		return
	## A guest calls the coin on the host's table; the flip then plays on both screens from the host's view.
	if _client_net("call_coin", {"heads": heads}):
		coin_call_row.visible = false
		coin_status.text = "You called %s…" % ("heads" if heads else "tails")
		return
	_coin_state = 1
	session.call_coin(heads)
	coin_call_row.visible = false
	coin_status.text = "You called %s…" % ("heads" if heads else "tails")
	_play_coin_sound()
	var tw := create_tween()
	var delay := 0.06
	for i in 14:
		var face_text := "HEADS" if i % 2 == 0 else "TAILS"
		tw.tween_callback(func() -> void: coin_face.text = face_text)
		tw.tween_interval(delay)
		delay += 0.025
	tw.tween_callback(_coin_landed)


func _coin_landed() -> void:
	if session == null:
		return
	coin_face.text = "HEADS" if session.coin_heads else "TAILS"
	var wins: bool = session.first_player == session.you_seat
	coin_status.text = ("It's %s. You go first!" if wins else "It's %s. " + _rival_name() + " goes first.") % ("heads" if session.coin_heads else "tails")
	coin_continue.visible = true
	_coin_state = 2


func _on_coin_continue() -> void:
	if session == null or _coin_state != 2:
		return
	session.finish_coin_flip()
	_coin_state = 0
	_refresh()
	if session.first_player != session.you_seat:
		_set_status("%s won the flip and goes first." % _rival_name())


func _build_mulligan_overlay() -> void:
	mulligan_overlay = ColorRect.new()
	mulligan_overlay.color = Color(0.02, 0.03, 0.04, 0.88)
	mulligan_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mulligan_overlay.offset_top = 44
	mulligan_overlay.z_index = 85
	mulligan_overlay.visible = false
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	mulligan_overlay.add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.set_corner_radius_all(12)
	st.set_border_width_all(2)
	st.border_color = GOLD
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 14
	st.content_margin_bottom = 14
	panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	mulligan_title = Label.new()
	mulligan_title.text = "Keep hand?"
	mulligan_title.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mulligan_title.add_theme_font_size_override("font_size", 26)
	mulligan_title.add_theme_color_override("font_color", GOLD)
	col.add_child(mulligan_title)
	mulligan_sub = Label.new()
	mulligan_sub.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	mulligan_sub.add_theme_color_override("font_color", MUTED)
	col.add_child(mulligan_sub)
	mulligan_hand_row = HBoxContainer.new()
	mulligan_hand_row.alignment = BoxContainer.ALIGNMENT_CENTER
	mulligan_hand_row.add_theme_constant_override("separation", 8)
	col.add_child(mulligan_hand_row)
	var btns := HBoxContainer.new()
	btns.alignment = BoxContainer.ALIGNMENT_CENTER
	btns.add_theme_constant_override("separation", 16)
	keep_btn = Button.new()
	keep_btn.text = "KEEP"
	keep_btn.custom_minimum_size = Vector2(160, 44)
	keep_btn.add_theme_font_size_override("font_size", 18)
	var keep_st := StyleBoxFlat.new()
	keep_st.bg_color = TURN_GREEN.darkened(0.1)
	keep_st.set_corner_radius_all(8)
	keep_btn.add_theme_stylebox_override("normal", keep_st)
	keep_btn.add_theme_color_override("font_color", Color(0.06, 0.12, 0.05))
	keep_btn.pressed.connect(_on_keep_hand)
	btns.add_child(keep_btn)
	mulligan_btn = Button.new()
	mulligan_btn.text = "MULLIGAN"
	mulligan_btn.custom_minimum_size = Vector2(160, 44)
	mulligan_btn.add_theme_font_size_override("font_size", 18)
	var mul_st := StyleBoxFlat.new()
	mul_st.bg_color = YOU_EMBER
	mul_st.set_corner_radius_all(8)
	mulligan_btn.add_theme_stylebox_override("normal", mul_st)
	mulligan_btn.add_theme_color_override("font_color", Color(0.98, 0.94, 0.88))
	mulligan_btn.pressed.connect(_on_mulligan_hand)
	btns.add_child(mulligan_btn)
	powder_btn = Button.new()
	powder_btn.text = "SERUM POWDER"
	powder_btn.tooltip_text = "Exile this hand and draw as many new cards. It isn't a mulligan."
	powder_btn.custom_minimum_size = Vector2(170, 44)
	powder_btn.add_theme_font_size_override("font_size", 18)
	powder_btn.visible = false
	powder_btn.pressed.connect(_on_powder_hand)
	btns.add_child(powder_btn)
	col.add_child(btns)
	panel.add_child(col)
	center.add_child(panel)
	add_child(mulligan_overlay)


func _make_card_face(card: Dictionary, sz: Vector2) -> Control:
	var wrap := PanelContainer.new()
	wrap.custom_minimum_size = sz
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var bg := StyleBoxFlat.new()
	bg.bg_color = Color(0.08, 0.07, 0.06)
	bg.set_corner_radius_all(8)
	bg.set_border_width_all(2)
	bg.border_color = GOLD.darkened(0.2)
	wrap.add_theme_stylebox_override("panel", bg)
	var cat := _catalog()
	var tex: Texture2D = null
	if cat:
		tex = cat.texture_for(card, "normal") if sz.x >= 120 else cat.texture_for(card, "small")
		if tex == null:
			tex = cat.texture_for(card, "small")
	if tex:
		var tr := TextureRect.new()
		tr.texture = tex
		tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
		tr.custom_minimum_size = sz
		tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
		tr.name = "art_tex"
		wrap.add_child(tr)
		_upgrade_face_when_art_arrives(wrap, card, sz)
		return wrap
	_upgrade_face_when_art_arrives(wrap, card, sz)
	var caption := CardFaceScript.art_caption(card)
	var inner := VBoxContainer.new()
	inner.mouse_filter = Control.MOUSE_FILTER_IGNORE
	inner.add_theme_constant_override("separation", 2)
	var name_row := HBoxContainer.new()
	name_row.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var n := Label.new()
	n.text = str(card.get("name", "?"))
	n.size_flags_horizontal = SIZE_EXPAND_FILL
	n.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	n.add_theme_font_size_override("font_size", 11 if sz.x < 100 else 13)
	n.add_theme_color_override("font_color", Color(0.98, 0.96, 0.9))
	name_row.add_child(n)
	var mc := Label.new()
	mc.text = str(card.get("mana_cost", ""))
	mc.add_theme_font_size_override("font_size", 10)
	mc.add_theme_color_override("font_color", GOLD)
	name_row.add_child(mc)
	inner.add_child(name_row)
	var art_box := ColorRect.new()
	art_box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	art_box.color = card.get("color", Color(0.32, 0.14, 0.08, 0.95))
	art_box.custom_minimum_size = Vector2(sz.x - 12, maxf(28.0, sz.y * 0.38))
	if caption != "":
		var art_lab := Label.new()
		art_lab.text = caption
		art_lab.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
		art_lab.vertical_alignment = VERTICAL_ALIGNMENT_CENTER
		art_lab.add_theme_font_size_override("font_size", 10)
		art_lab.add_theme_color_override("font_color", Color(1, 1, 1, 0.72))
		art_lab.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		art_lab.mouse_filter = Control.MOUSE_FILTER_IGNORE
		art_box.add_child(art_lab)
	inner.add_child(art_box)
	var ty := Label.new()
	ty.text = str(card.get("type", ""))
	ty.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	ty.add_theme_font_size_override("font_size", 9)
	ty.add_theme_color_override("font_color", MUTED)
	inner.add_child(ty)
	var tx := Label.new()
	tx.text = str(card.get("text", ""))
	tx.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	tx.add_theme_font_size_override("font_size", 9)
	tx.add_theme_color_override("font_color", INK)
	tx.size_flags_vertical = SIZE_EXPAND_FILL
	inner.add_child(tx)
	var pt := str(card.get("power", ""))
	if pt != "":
		var ptl := Label.new()
		ptl.text = "%s/%s" % [pt, str(card.get("toughness", ""))]
		ptl.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
		ptl.add_theme_color_override("font_color", GOLD)
		inner.add_child(ptl)
	wrap.add_child(inner)
	return wrap


## A card picture still downloading ("Loading art...") turns into the full card image as soon as it arrives,
## and the small image is upgraded to the large one when that lands.
func _upgrade_face_when_art_arrives(wrap: Control, card: Dictionary, sz: Vector2) -> void:
	var cat := _catalog()
	if cat == null or not cat.has_signal("art_updated") or not CardFaceScript.has_artwork(card):
		return
	var cb := func(_cid: String) -> void:
		if not is_instance_valid(wrap):
			return
		var t: Texture2D = cat.texture_for(card, "normal")
		if t == null:
			return
		var tr := wrap.get_node_or_null("art_tex") as TextureRect
		if tr == null:
			for ch in wrap.get_children():
				ch.queue_free()
			tr = TextureRect.new()
			tr.name = "art_tex"
			tr.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
			tr.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_COVERED
			tr.custom_minimum_size = sz
			tr.mouse_filter = Control.MOUSE_FILTER_IGNORE
			wrap.add_child(tr)
		tr.texture = t
	cat.art_updated.connect(cb)
	wrap.tree_exited.connect(func() -> void:
		if cat.art_updated.is_connected(cb):
			cat.art_updated.disconnect(cb))


func _refresh_mulligan() -> void:
	if mulligan_overlay == null:
		return
	var board = _board()
	## A guest has no session of its own: everything comes from the host's view (see GameNet.receive_view).
	var app := get_node_or_null("/root/AppState")
	var guest: bool = app != null and app.is_mp_client()
	var st := -1
	var you_kept := false
	var rival_kept := true
	if session != null and not guest:
		st = session.match_start
		you_kept = bool(session.kept.get(session.you_seat, false))
		rival_kept = bool(session.kept.get(1 - int(session.you_seat), true))
	elif board is TableView:
		st = int(board.match_start)
		you_kept = bool(board.you_kept)
		rival_kept = bool(board.rival_kept)
	if st < 0:
		mulligan_overlay.visible = false
		return
	var deciding := st == GameSession.MatchStart.MULLIGAN_DECISION or st == GameSession.MatchStart.PUT_BACK
	## Once you have kept (and put cards back), the screen is yours again while you wait for the other player.
	var show := deciding and not you_kept
	mulligan_overlay.visible = show
	if deciding and you_kept and not rival_kept:
		if not _mulligan_wait_shown:
			_mulligan_wait_shown = true
			_set_status("Hand kept. Waiting for the other player to keep or mulligan.")
	else:
		_mulligan_wait_shown = false
	if not show:
		return
	powder_btn.visible = false
	var you: Dictionary = board.you if board != null else {}
	var hand: Array = you.get("hand", [])
	var lib_n := int(you.get("library", 0))
	var mcount := int(you.get("mulligans", 0))
	var guest_put: int = int(board.putback_you) if guest and board is TableView else 0
	if guest_put > 0:
		mulligan_title.text = "Put %d card(s) on the bottom" % guest_put
		mulligan_sub.text = "Click a card. Library %d. Mulligans: %d" % [lib_n, mcount]
		keep_btn.visible = false
		mulligan_btn.visible = false
	elif st == GameSession.MatchStart.PUT_BACK and session != null and not guest:
		mulligan_title.text = "Put %d card(s) on the bottom" % session.put_back_remaining
		mulligan_sub.text = "Click a card. Library %d. Mulligans: %d" % [lib_n, mcount]
		keep_btn.visible = false
		mulligan_btn.visible = false
	else:
		powder_btn.visible = hand.any(func(c: Variant) -> bool: return c is Dictionary and bool((c as Dictionary).get("powder", false)))
		mulligan_title.text = "Keep hand?"
		mulligan_sub.text = "Opening 7  ·  Library remaining: %d  ·  Mulligans: %d" % [lib_n, mcount]
		keep_btn.visible = true
		mulligan_btn.visible = true
	_clear(mulligan_hand_row)
	var sig := "%d:%d:%d" % [st, mcount, hand.size()]
	var animate := sig != _mulligan_sig
	_mulligan_sig = sig
	var i := 0
	for card in hand:
		var face := _make_card_face(card, Vector2(132, 184))
		var b := Button.new()
		b.custom_minimum_size = Vector2(132, 184)
		b.clip_contents = true
		var empty := StyleBoxEmpty.new()
		b.add_theme_stylebox_override("normal", empty)
		b.add_theme_stylebox_override("hover", empty)
		face.mouse_filter = Control.MOUSE_FILTER_IGNORE
		face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(face)
		var cid := str(card.get("id", ""))
		b.pressed.connect(_on_mulligan_card.bind(cid))
		if animate:
			b.modulate.a = 0.0
			var tw := create_tween()
			tw.tween_interval(0.07 * i)
			tw.tween_property(b, "modulate:a", 1.0, 0.18)
		mulligan_hand_row.add_child(b)
		i += 1


func _on_mulligan_card(card_id: String) -> void:
	if session == null:
		return
	if _is_guest():
		var gb = _board()
		if gb != null and int(gb.putback_you) > 0:
			_client_net("put_back", {"id": int(card_id)})
		return
	if session.match_start == GameSession.MatchStart.PUT_BACK:
		session.put_back_card(int(card_id))
		_refresh()
		if session.can_play():
			_set_status("Hand kept. Library %d. Your turn." % session.engine.library_size(0))
		elif session.put_back_remaining > 0:
			_set_status("Put %d more on the bottom." % session.put_back_remaining)


func _on_keep_hand() -> void:
	if _client_net("keep"):
		return
	if session == null:
		return
	session.keep_hand(0)
	_refresh()
	if session.can_play():
		_set_status("Hand kept. Library %d. Your turn." % session.engine.library_size(0))
	else:
		_set_status("Put cards on the bottom of your library.")


func _on_powder_hand() -> void:
	if _client_net("powder"):
		return
	if session != null and session.use_powder(0):
		_refresh()
		_set_status("Serum Powder: your hand is exiled and you drew a new one.")


func _on_mulligan_hand() -> void:
	if _client_net("mulligan"):
		return
	if session == null:
		return
	session.take_mulligan(0)
	_refresh()
	_set_status("Mulligan %d. New 7 from the shuffled library." % session.engine.state.players[0].mulligan_count)


var bug_dialog: ConfirmationDialog
var bug_happened: TextEdit
var bug_didnt: TextEdit
var bug_saved_dialog: AcceptDialog
var _bug_last_path: String = ""
var _bug_last_text: String = ""


## "Report a bug": two text boxes (what happened, what didn't), saved with the last 3 turns of the match (see BugReport).
func _build_bug_report_dialog() -> void:
	bug_dialog = ConfirmationDialog.new()
	bug_dialog.title = "Report a bug"
	bug_dialog.ok_button_text = "Save report"
	bug_dialog.min_size = Vector2i(640, 560)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 6)
	var info := Label.new()
	info.text = "Saves the last 3 turns of this match (play-by-play, engine events, both boards, the stack and the cards the engine can't read yet) together with what you write here."
	info.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	info.custom_minimum_size = Vector2(600, 0)
	col.add_child(info)
	var l1 := Label.new()
	l1.text = "What happened?"
	col.add_child(l1)
	bug_happened = TextEdit.new()
	bug_happened.placeholder_text = "e.g. I activated the ability and the creature got no bonus."
	bug_happened.custom_minimum_size = Vector2(600, 130)
	bug_happened.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(bug_happened)
	var l2 := Label.new()
	l2.text = "What didn't happen (what should have)?"
	col.add_child(l2)
	bug_didnt = TextEdit.new()
	bug_didnt.placeholder_text = "e.g. It should have got +2/+0 until end of turn."
	bug_didnt.custom_minimum_size = Vector2(600, 130)
	bug_didnt.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	col.add_child(bug_didnt)
	bug_dialog.add_child(col)
	bug_dialog.confirmed.connect(_on_bug_report_save)
	add_child(bug_dialog)
	bug_saved_dialog = AcceptDialog.new()
	bug_saved_dialog.title = "Bug report saved"
	bug_saved_dialog.add_button("Open folder", false, "open_folder")
	bug_saved_dialog.add_button("Copy report", false, "copy")
	bug_saved_dialog.custom_action.connect(_on_bug_saved_action)
	add_child(bug_saved_dialog)


func _on_report_bug() -> void:
	if bug_dialog == null:
		return
	bug_happened.text = ""
	bug_didnt.text = ""
	bug_dialog.popup_centered()
	bug_happened.grab_focus()


func _on_bug_report_save() -> void:
	var report := BugReport.build(session, bug_happened.text, bug_didnt.text, "BF-%d" % BUILD)
	var path := BugReport.save(report)
	_bug_last_text = BugReport.to_text(report)
	if path == "":
		_set_status("Could not save the bug report.")
		return
	_bug_last_path = ProjectSettings.globalize_path(path)
	bug_saved_dialog.dialog_text = "Saved:\n%s\n\nIt holds the last 3 turns, both boards, the stack and what you wrote. Send this file along to get the problem fixed." % _bug_last_path
	bug_saved_dialog.popup_centered()
	_set_status("Bug report saved.")


func _on_bug_saved_action(action: StringName) -> void:
	if action == &"open_folder":
		OS.shell_open(_bug_last_path.get_base_dir())
	elif action == &"copy":
		DisplayServer.clipboard_set(_bug_last_text)
		_set_status("Bug report copied to the clipboard.")


func _build_quit_confirm() -> void:
	quit_dialog = ConfirmationDialog.new()
	quit_dialog.title = "Leave match"
	quit_dialog.dialog_text = "Leave this match and return to the main menu?"
	quit_dialog.ok_button_text = "Leave"
	quit_dialog.confirmed.connect(_leave_to_menu)
	add_child(quit_dialog)


func _on_menu() -> void:
	var app_m := get_node_or_null("/root/AppState")
	for node in menu_solo_nodes:
		(node as Control).visible = not (app_m != null and app_m.is_mp())
	menu_overlay.visible = true

func _hide_menu() -> void:
	menu_overlay.visible = false

func _on_open_import() -> void:
	_hide_menu()
	if import_overlay:
		import_overlay.open()


func _on_play_imported(deck: NormalizedDeck, rows: Dictionary) -> void:
	_mulligan_sig = ""
	if session == null:
		session = GameSession.new()
		session.manual_draw = true
		session.coin_flip = true
		session.debug_enabled = DEBUG_MATCH
	session.start_imported(deck, rows)
	_refresh()
	_set_status("Imported %s. Keep or Mulligan." % deck.name)


func _on_new_game() -> void:
	_mulligan_sig = ""
	## The same two decks that were chosen in the menu (it used to start the generated Krenko-vs-Talrand demo).
	session = GameSession.new()
	session.manual_draw = true
	session.coin_flip = true
	session.debug_enabled = DEBUG_MATCH
	_start_from_app_state()
	menu_overlay.visible = false
	if dice_overlay:
		dice_overlay.visible = false
	_was_tapped.clear()
	_refresh()
	_set_status("Opening hand — Keep or Mulligan. Library %d." % session.engine.library_size(0))

func _on_art_updated(_card_id: String) -> void:
	_refresh()


## Online: true (with a message) while it is the other player's turn to act, so the buttons don't fire on the host's
## table out of turn.
func _mp_wait() -> bool:
	var app := get_node_or_null("/root/AppState")
	if app == null or not app.is_mp():
		return false
	var b = _board()
	if b == null or bool(b.your_priority):
		return false
	_set_status("Waiting for %s…" % str(b.rival.get("name", "the other player")))
	return true


## Tells the guest why their action didn't work (the host's session recorded the reason).
func _notice_if_failed() -> void:
	var net := get_node_or_null("/root/GameNet")
	if net != null and session != null and session.last_error != "":
		net.send_notice(_for_guest, session.last_error)


## Online, host side: the guest's connection dropped. Their seat is held; the game waits for them.
func _on_peer_dropped(player_name: String, seconds: int) -> void:
	_show_net_banner("%s lost their connection — waiting up to %d minutes for them to come back…" % [player_name, seconds / 60])


func _on_peer_rejoined(player_name: String) -> void:
	_net_banner.visible = false
	_set_status("%s is back." % player_name)
	_refresh()  ## sends the whole board to them again


## Online, guest side: the host's connection dropped and the game keeps trying to get back in.
func _on_connection_lost(seconds: int) -> void:
	_show_net_banner("Lost the connection to the host — trying to reconnect for up to %d minutes…" % (seconds / 60))


func _on_connection_restored() -> void:
	_net_banner.visible = false
	_set_status("Reconnected.")
	_refresh()


func _show_net_banner(text: String) -> void:
	if _net_banner != null:
		_net_banner.text = text
		_net_banner.visible = true


## Online: the other player left or lost their connection. The match can't go on, so say so and offer the way out.
func _on_peer_left(player_name: String) -> void:
	if _net_banner != null:
		_net_banner.visible = false
	if gameover_overlay == null:
		return
	if _gameover_shown:
		return  ## the game was already decided; leaving afterwards is normal
	_peer_left = true
	gameover_title.text = "MATCH ENDED"
	gameover_title.add_theme_color_override("font_color", MUTED)
	gameover_sub.text = "%s left the match." % player_name
	gameover_again.visible = false
	gameover_overlay.visible = true


func _finish_coin_mp() -> void:
	if session != null and session.match_start == GameSession.MatchStart.COIN_FLIP and session.flip_called:
		session.finish_coin_flip()
		_coin_state = 0
		_refresh()


## A guest clicked a card ("menu") or chose one of its ways to be played ("menu_pick"). Runs as the guest's seat.
## One plain way plays at once; several are sent to the guest as a pick screen, like the host's own table shows.
func _net_card_menu(kind: String, oid: int, index: int, player_id: int) -> void:
	if kind == "menu":
		session.settle_for(oid)
	var menu: Array = session.card_menu(oid)
	if kind == "menu_pick":
		if index >= 0 and index < menu.size():
			session.run_card_entry(oid, menu[index])
		return
	var obj: GameObject = session.engine.state.objects.get(oid)
	var zone_battlefield: bool = obj != null and obj.zone == EngineEnums.ZoneId.BATTLEFIELD
	var plain_only: bool = menu.size() == 1 and str((menu[0] as Dictionary).kind) == "cast" and (menu[0] as Dictionary).extra.is_empty()
	var one_usable: bool = menu.size() == 1 and not bool((menu[0] as Dictionary).get("disabled", false))
	var ask: bool = menu.size() > 1 or (menu.size() == 1 and not plain_only and not zone_battlefield) or (zone_battlefield and menu.size() == 1 and not one_usable)
	if ask:
		var entries: Array = []
		for en in menu:
			entries.append({"label": str(en.label), "detail": str(en.detail), "disabled": bool((en as Dictionary).get("disabled", false))})
		var name_s := "Card"
		if obj != null and obj.definition is CardDefinition:
			name_s = (obj.definition as CardDefinition).name
		var net := get_node_or_null("/root/GameNet")
		if net != null:
			net.send_menu(_for_guest, oid, name_s, entries)
		return
	if zone_battlefield and menu.size() == 1:
		session.run_card_entry(oid, menu[0])
	elif zone_battlefield:
		session.activate_auto(oid)
	else:
		session.cast_auto(player_id, oid)


## Guest: the host sent the ways to play the card that was clicked.
func _on_menu_received(oid: int, title: String, entries: Array) -> void:
	_open_card_menu(oid, entries, title, "Choose how to play it")


func app_is_mp() -> bool:
	var app := get_node_or_null("/root/AppState")
	return app != null and app.is_mp()


## The Audio button beside History opens a small panel with the two volume sliders (music, effects) and a mute box.
func _toggle_audio() -> void:
	if audio_panel == null:
		_build_audio_panel()
	audio_panel.visible = not audio_panel.visible


func _build_audio_panel() -> void:
	audio_panel = PanelContainer.new()
	audio_panel.set_anchors_preset(Control.PRESET_TOP_RIGHT)
	audio_panel.anchor_left = 1.0
	audio_panel.anchor_right = 1.0
	audio_panel.offset_left = -340
	audio_panel.offset_right = -12
	audio_panel.offset_top = 48
	audio_panel.z_index = 95
	var st := StyleBoxFlat.new()
	st.bg_color = UiStyle.BG
	st.border_color = GOLD.darkened(0.3)
	st.set_border_width_all(2)
	st.set_corner_radius_all(8)
	st.content_margin_left = 16
	st.content_margin_right = 16
	st.content_margin_top = 12
	st.content_margin_bottom = 14
	audio_panel.add_theme_stylebox_override("panel", st)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	var head := HBoxContainer.new()
	var title := Label.new()
	title.text = "AUDIO"
	title.add_theme_font_size_override("font_size", 18)
	title.add_theme_color_override("font_color", GOLD)
	title.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.flat = true
	close.pressed.connect(_toggle_audio)
	head.add_child(close)
	col.add_child(head)
	var sub := Label.new()
	sub.text = "SOUND SETTINGS"
	sub.add_theme_font_size_override("font_size", 12)
	sub.add_theme_color_override("font_color", MUTED)
	col.add_child(sub)
	var sfx_node := get_node_or_null("/root/Sfx")
	col.add_child(_audio_row("Master Volume", "speaker", sfx_node.master if sfx_node != null else 1.0, func(v: float) -> void:
		if sfx_node != null:
			sfx_node.set_master(v)))
	col.add_child(_audio_row("Music", "note", music.volume if music != null else 0.7, func(v: float) -> void:
		if music != null:
			music.set_volume(v)))
	col.add_child(_audio_row("Effects", "swords", sfx_node.volume if sfx_node != null else 0.7, func(v: float) -> void:
		if sfx_node != null:
			sfx_node.set_volume(v)))
	var mute := CheckBox.new()
	mute.text = "Mute music"
	mute.button_pressed = music != null and music.muted
	mute.toggled.connect(func(on: bool) -> void:
		if music != null:
			music.set_muted(on)
	)
	col.add_child(mute)
	audio_panel.add_child(col)
	audio_panel.visible = false
	add_child(audio_panel)


## One audio row: icon, name, slider and percentage. `on_change` gets the new volume as 0..1.
func _audio_row(label_text: String, icon_kind: String, start: float, on_change: Callable) -> Control:
	var row := HBoxContainer.new()
	row.add_theme_constant_override("separation", 10)
	row.add_child(AudioIcon.new(icon_kind))
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 2)
	col.size_flags_horizontal = SIZE_EXPAND_FILL
	var head := HBoxContainer.new()
	var lab := Label.new()
	lab.text = label_text
	lab.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(lab)
	var pct := Label.new()
	pct.text = "%d%%" % int(round(start * 100.0))
	pct.add_theme_color_override("font_color", GOLD)
	head.add_child(pct)
	col.add_child(head)
	var sl := HSlider.new()
	sl.min_value = 0
	sl.max_value = 100
	sl.step = 1
	sl.value = start * 100.0
	sl.custom_minimum_size = Vector2(190, 18)
	sl.value_changed.connect(func(v: float) -> void:
		pct.text = "%d%%" % int(v)
		on_change.call(v / 100.0)
	)
	col.add_child(sl)
	row.add_child(col)
	return row


# --- Override menu ---------------------------------------------------------------------------------------------
## Table-fixing actions (add mana, change life, kill, revive, make tokens ...). Against the bot they happen at once; online
## the other player is asked first and must say yes. A card action stays "armed": click cards on the table to apply it to
## each, and stop with Esc or the banner.
var _override_panel: OverridePanel = null
var _override_op: Dictionary = {}
var _override_banner: Button = null
var _override_dialog: ChoiceDialog = null
var _consent_queue: Array = []
var _override_asks: Dictionary = {}  ## host: id -> the action the guest is being asked about
var _override_next_id: int = 1


func _override_online() -> bool:
	return _is_guest() or (session != null and session.skip_ai)


func _on_override() -> void:
	if _override_panel != null and is_instance_valid(_override_panel):
		_close_override_panel()
		return
	if session == null and not _is_guest():
		return
	_override_panel = OverridePanel.new()
	_override_panel.z_index = 90
	add_child(_override_panel)
	_override_panel.setup(_rival_name(), _override_online(), not _is_guest())
	_override_panel.act.connect(_override_request)
	_override_panel.arm.connect(_override_arm)
	_override_panel.pick_card.connect(_override_pick_card)
	_override_panel.closed.connect(_close_override_panel)
	_override_panel.position = Vector2(maxf(8.0, get_viewport_rect().size.x - 580.0), 56.0)
	_place_override_panel.call_deferred()


## Once the panel has its real size, keep it fully on the screen.
func _place_override_panel() -> void:
	if _override_panel != null and is_instance_valid(_override_panel):
		_override_panel.position.x = maxf(8.0, get_viewport_rect().size.x - _override_panel.size.x - 12.0)


func _close_override_panel() -> void:
	if _override_panel != null and is_instance_valid(_override_panel):
		_override_panel.queue_free()
	_override_panel = null


## Pick a card action, then click cards on the table.
func _override_arm(op: Dictionary, hint: String) -> void:
	_override_op = op
	_close_override_panel()
	if _override_banner == null:
		_override_banner = Button.new()
		_override_banner.z_index = 85
		_override_banner.add_theme_font_size_override("font_size", 16)
		_override_banner.set_anchors_and_offsets_preset(Control.PRESET_CENTER_TOP)
		_override_banner.offset_top = 56
		_override_banner.pressed.connect(_override_disarm)
		add_child(_override_banner)
	_override_banner.text = "Override: %s — click cards  (Esc or click here to stop)" % hint
	_override_banner.visible = true


func _override_disarm() -> void:
	_override_op = {}
	if _override_banner != null:
		_override_banner.visible = false
	_set_status("Override stopped.")


## A card was clicked while an action is armed: apply it to that card. True if the click was used up.
func _override_card_clicked(card_id: String) -> bool:
	if _override_op.is_empty():
		return false
	var op := _override_op.duplicate()
	op["object_id"] = int(card_id)
	_override_request(op)
	return true


## Do it, or ask first: against the bot at once; as the host the guest is asked; as the guest the host is asked.
func _override_request(op: Dictionary) -> void:
	if _is_guest():
		_client_net("override", {"op": op})
		_set_status("Asked the host to allow it…")
		return
	if session == null:
		return
	if session.skip_ai:
		var id := _override_next_id
		_override_next_id += 1
		_override_asks[id] = op
		var net := get_node_or_null("/root/GameNet")
		var text: String = session.override_describe(op)
		if net != null:
			net.send_override_ask(1, id, text)
		_set_status("Waiting for %s to allow: %s." % [_rival_name(), text])
		return
	_override_do(op, session.you_seat)


func _override_do(op: Dictionary, caller: int) -> void:
	var text: String = session.override_describe(op, caller)
	var err: String = session.override_apply(op, caller)
	_refresh()
	if err == "":
		_tap_sfx("card")
	_set_status(("Override: %s." % text) if err == "" else err)


## Host: the guest asks to change the table. The host decides.
func _on_guest_override(op: Variant, seat: int) -> void:
	if not (op is Dictionary) or session == null:
		return
	var plain: Dictionary = op
	var text: String = session.override_describe(plain, seat)
	var host_name := str(session.engine.state.players[session.you_seat].name)
	_ask_consent("%s wants to change the table" % _rival_name(), text, func(yes: bool) -> void:
		var net := get_node_or_null("/root/GameNet")
		if yes:
			var err: String = session.override_apply(plain, seat)
			_refresh()
			if net != null:
				net.send_notice(seat, ("Allowed: %s." % text) if err == "" else err)
			_set_status(("Allowed: %s." % text) if err == "" else err)
		else:
			if net != null:
				net.send_notice(seat, "%s declined: %s." % [host_name, text])
			_set_status("You declined: %s." % text)
	)


## Host: the guest answered a request the host made.
func _on_override_vote(id: int, yes: bool) -> void:
	if not _override_asks.has(id) or session == null:
		return
	var op: Dictionary = _override_asks[id]
	_override_asks.erase(id)
	if yes:
		_override_do(op, session.you_seat)
	else:
		_set_status("%s declined: %s." % [_rival_name(), session.override_describe(op)])


## Guest: the host asks to change the table.
func _on_override_asked(id: int, text: String) -> void:
	_ask_consent("%s wants to change the table" % _rival_name(), text, func(yes: bool) -> void:
		_client_net("override_vote", {"id": id, "yes": yes})
	)


## One yes / no question at a time, over the table.
func _ask_consent(title: String, text: String, on_answer: Callable) -> void:
	_consent_queue.append([title, text, on_answer])
	if _override_dialog == null:
		_consent_next()


func _consent_next() -> void:
	if _consent_queue.is_empty():
		_override_dialog = null
		return
	var item: Array = _consent_queue.pop_front()
	var d := ChoiceDialog.new()
	_override_dialog = d
	add_child(d)
	d.show_choices(str(item[0]), str(item[1]), [{"value": true, "label": "Allow"}, {"value": false, "label": "Decline", "mine": false}], "")
	d.picked.connect(func(v: Variant) -> void:
		d.queue_free()
		_override_dialog = null
		(item[2] as Callable).call(bool(v))
		_consent_next()
	)


## "Revive", "Tutor", "Play from hand" ...: choose which card from one of your piles.
func _override_pick_card(zone: String, to: String, title: String) -> void:
	_close_override_panel()
	var options: Array = []
	if zone == "LIBRARY":
		if session == null or _is_guest():
			return
		for c in session.override_pile("LIBRARY"):
			options.append({"value": int(c.id), "label": str(c.name), "detail": str(c.detail)})
	else:
		var v = _board()
		var key: String = {"GRAVEYARD": "graveyard_cards", "EXILE": "exile_cards", "HAND": "hand"}.get(zone, "")
		if v == null or key == "":
			return
		for c in v.you.get(key, []):
			options.append({"value": int(str(c.get("id", "0"))), "label": str(c.get("name", "Card")), "detail": str(c.get("type_line", c.get("type", "")))})
	if options.is_empty():
		_set_status("There is nothing there.")
		return
	var d := ChoiceDialog.new()
	add_child(d)
	d.show_choices(title, "%d cards" % options.size(), options, "Cancel")
	d.picked.connect(func(value: Variant) -> void:
		d.queue_free()
		_override_request({"op": "move", "object_id": int(value), "to": to})
	)
	d.cancelled.connect(func() -> void: d.queue_free())


func _exit_tree() -> void:
	var sfx_node := get_node_or_null("/root/Sfx")
	if sfx_node != null:
		sfx_node.set_match_active(false)


## The coin toss sound (Sfx synthesizes it, or plays audio/sfx/coin_flip.ogg if you add one).
func _play_coin_sound() -> void:
	var sfx_node := get_node_or_null("/root/Sfx")
	if sfx_node != null:
		sfx_node.play_coin_flip()


# --- Attacking with the mouse: double-click each attacker, then right-click and choose Attack (or press Attack) ----

var _last_chip_click := {"id": "", "t": 0}


## Left double-click on a permanent adds / removes it as an attacker; right-click opens the Attack menu.
func _on_chip_input(ev: InputEvent, cid: String) -> void:
	var mb := ev as InputEventMouseButton
	if mb == null or not mb.pressed:
		return
	if mb.button_index == MOUSE_BUTTON_LEFT:
		var now := Time.get_ticks_msec()
		## The board is rebuilt after the first click, so a double-click is recognised by card and time too.
		var dbl: bool = mb.double_click or (str(_last_chip_click.id) == cid and now - int(_last_chip_click.t) <= 400)
		_last_chip_click = {"id": cid, "t": now}
		if dbl:
			_last_chip_click = {"id": "", "t": 0}
			_on_card_double_click.call_deferred(cid)
	elif mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_card_context.call_deferred(cid)


func _on_hand_chip_input(ev: InputEvent, cid: String) -> void:
	var mb := ev as InputEventMouseButton
	if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_RIGHT:
		_open_card_context.call_deferred(cid)


## Double-click one of your creatures that can attack: it joins the attack (no menu, no confirmation). The first one
## starts the attack step; double-click it again to take it back out.
func _on_card_double_click(cid: String) -> void:
	if _in_blocking_mode():
		return
	var v = _board()
	if v == null or not bool(v.active_is_you) or not _card_in(v.you.get("creatures", []), cid):
		return
	if not _in_attack_mode():
		if _mp_wait():
			return
		_pending_attackers.clear()
		if _is_guest():
			if not bool(v.can_attack):
				_set_status("None of your creatures can attack right now.")
				return
			_guest_attack = true
		else:
			if session == null or not session.can_play():
				return
			var r: SubmitResult = session.begin_attack()
			if not r.ok:
				_refresh()
				_set_status(r.error)
				return
	_on_attack_click(cid)


# Right-click menu and the inspector ---------------------------------------------------------------------------------------

const CTX_INSPECT := 9000
const CTX_PLAY_LAND := 9001
const CTX_GUEST_PLAY := 9002
const CTX_TARGET := 9003
const CTX_ATTACK := 9004
const CTX_CLEAR_ATTACK := 9005
const CTX_TOGGLE_ATTACK := 9006
const CTX_AIM := 9007


func _is_yours(cid: String) -> bool:
	var v = _board()
	if v == null:
		return false
	for key in ["hand", "creatures", "noncreatures", "lands", "command"]:
		if _card_in(v.you.get(key, []), cid):
			return true
	return false


## The entries of a card's menu (GameSession.card_menu), at the host (a guest asks the host). Another player's card offers only
## what you may do with it ("Any player may activate this ability").
func _menu_for(cid: String) -> Array:
	if session == null or session.engine == null or _is_guest():
		return []
	return session.card_menu(int(cid))


## Right-click a card: its menu. Inspect it; every way to play or use it (greyed out, with the reason as the tooltip, when it
## can't be used now); choose it while a target is being chosen; attack or clear attackers while picking them.
func _open_card_context(cid: String) -> void:
	var menu := _card_context_menu(cid)
	if menu == null:
		return
	menu.popup_hide.connect(menu.queue_free)
	add_child(menu)
	menu.popup(Rect2i(Vector2i(get_global_mouse_position()), Vector2i.ZERO))


## The menu itself (not shown yet): null when the card isn't on the table.
func _card_context_menu(cid: String) -> PopupMenu:
	var v = _board()
	var card: Dictionary = v.find_card(cid) if v != null else {}
	if card.is_empty():
		return null
	var menu := PopupMenu.new()
	menu.add_separator(str(card.get("name", "Card")))
	if _targeting.has(cid):
		menu.add_item("Choose as the target", CTX_TARGET)
	menu.add_item("Inspect   (I)", CTX_INSPECT)
	var entries := _menu_for(cid)
	var yours := _is_yours(cid)
	if yours and _is_guest() and _targeting.is_empty():
		menu.add_item("Play or use…", CTX_GUEST_PLAY)
	if yours and not _is_guest() and str(card.get("zone", "")) == "hand" and str(card.get("kind", "")) == "land":
		menu.add_item("Play this land", CTX_PLAY_LAND)
	if not entries.is_empty() and _targeting.is_empty():
		menu.add_separator("Play or use")
		for i in entries.size():
			var e: Dictionary = entries[i]
			var label := str(e.get("label", ""))
			if label.length() > 72:
				label = label.substr(0, 70) + "…"
			menu.add_item(label, i)
			var idx := menu.get_item_index(i)
			menu.set_item_tooltip(idx, str(e.get("detail", "")))
			menu.set_item_disabled(idx, bool(e.get("disabled", false)))
	if _in_attack_mode() and _card_in(v.you.get("creatures", []), cid):
		menu.add_separator("Attack")
		menu.add_item("Take out of the attack" if _pending_attackers.has(cid) else "Add to the attack", CTX_TOGGLE_ATTACK)
		var n := _pending_attackers.size()
		menu.add_item("Attack with %d creature%s   (A)" % [n, "" if n == 1 else "s"], CTX_ATTACK)
		menu.set_item_disabled(menu.get_item_index(CTX_ATTACK), n == 0)
		menu.add_item("Clear attackers", CTX_CLEAR_ATTACK)
	if _can_aim_at(cid):
		menu.add_separator("Attack")
		menu.add_item("Attack this with the creatures you picked", CTX_AIM)
		menu.set_item_disabled(menu.get_item_index(CTX_AIM), _pending_attackers.is_empty())
	menu.id_pressed.connect(func(id: int) -> void: _on_card_context(id, cid, entries))
	return menu


## F1: the keyboard and mouse shortcuts, in a panel at the top of the table (it doesn't block the board; F1 or Esc closes it).
func _toggle_shortcut_help() -> void:
	if _shortcut_help != null:
		_shortcut_help.queue_free()
		_shortcut_help = null
		return
	var wrap := CenterContainer.new()
	wrap.set_anchors_and_offsets_preset(PRESET_TOP_WIDE)
	wrap.offset_top = 70
	wrap.mouse_filter = Control.MOUSE_FILTER_IGNORE
	wrap.z_index = 95
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.035, 0.065, 0.06, 0.96)
	st.border_color = GOLD
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.content_margin_left = 18
	st.content_margin_right = 18
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	panel.add_theme_stylebox_override("panel", st)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 18)
	grid.add_theme_constant_override("v_separation", 6)
	var title := Label.new()
	title.text = "Shortcuts"
	title.add_theme_color_override("font_color", GOLD)
	title.add_theme_font_size_override("font_size", 18)
	grid.add_child(title)
	var hint := Label.new()
	hint.text = "F1 or Esc to close"
	hint.add_theme_color_override("font_color", MUTED)
	grid.add_child(hint)
	for row in SHORTCUTS:
		var k := Label.new()
		k.text = str(row[0])
		k.add_theme_color_override("font_color", GOLD)
		grid.add_child(k)
		var what := Label.new()
		what.text = str(row[1])
		grid.add_child(what)
	panel.add_child(grid)
	wrap.add_child(panel)
	add_child(wrap)
	_shortcut_help = wrap


func _on_card_context(id: int, cid: String, entries: Array) -> void:
	match id:
		CTX_INSPECT:
			_inspect(cid)
		CTX_PLAY_LAND:
			_on_hand_card(cid)
		CTX_GUEST_PLAY:
			_client_net("menu", {"id": int(cid)})
		CTX_TARGET:
			_on_choice_picked(int(cid), "target")
		CTX_ATTACK:
			_confirm_attack()
		CTX_CLEAR_ATTACK:
			_pending_attackers.clear()
			_refresh()
		CTX_TOGGLE_ATTACK:
			_on_attack_click(cid)
		CTX_AIM:
			_on_aim_click(cid)
		_:
			if id >= 0 and id < entries.size():
				_menu_entries = entries
				_menu_oid = int(cid)
				_on_menu_picked(id)


## Look at a card closely in the docked side panel (CardInspector); the battlefield stays visible and clickable.
func _inspect(cid: String) -> void:
	var v = _board()
	var card: Dictionary = v.find_card(cid) if v != null and cid != "" else {}
	if card.is_empty():
		_set_status("Select a card first (click it), then press I.")
		return
	if _inspector == null:
		_inspector = CardInspector.new()
		add_child(_inspector)
		_inspector.closed.connect(func() -> void: _close_inspector())
		_inspector.action_picked.connect(_on_inspector_action)
	_fill_inspector(card)


var _inspector_actions: Array = []


func _fill_inspector(card: Dictionary) -> void:
	var cat := _catalog()
	var face: Control = null
	var tex: Texture2D = cat.texture_for(card, "normal") if cat != null and CardFaceScript.mode(card) == CardFaceScript.MODE_ART else null
	if tex != null:
		var art := TextureRect.new()
		art.texture = tex
		art.custom_minimum_size = Vector2(250, 350)
		art.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		art.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
		face = art
	else:
		face = _make_card_face(card, Vector2(250, 350))
	_inspector_actions = _menu_for(str(card.get("id", "")))
	_inspector.show_card(card, face, _inspector_actions)


## Keeps the inspector in step with the board (counters, abilities that became usable); closes it when the card is gone.
func _refresh_inspector() -> void:
	if _inspector == null:
		return
	var v = _board()
	var card: Dictionary = v.find_card(_inspector.card_id) if v != null else {}
	if card.is_empty():
		_close_inspector()
	else:
		_fill_inspector(card)


func _on_inspector_action(idx: int) -> void:
	if idx < 0 or idx >= _inspector_actions.size() or _inspector == null:
		return
	_menu_entries = _inspector_actions
	_menu_oid = int(_inspector.card_id)
	_on_menu_picked(idx)


func _close_inspector() -> bool:
	if _inspector == null:
		return false
	_inspector.queue_free()
	_inspector = null
	return true


## The inside of a life box: a panel that shades from a lighter top to a darker bottom in the player's colour, so the
## box reads as raised (the outer frame has the border and drop shadow).
func _life_face(content: Control, accent: Color) -> Control:
	var face := PanelContainer.new()
	var grad := Gradient.new()
	grad.set_color(0, accent.darkened(0.45))
	grad.set_color(1, accent.darkened(0.80))
	var gtex := GradientTexture2D.new()
	gtex.gradient = grad
	gtex.fill_from = Vector2(0, 0)
	gtex.fill_to = Vector2(0, 1)
	gtex.width = 4
	gtex.height = 64
	var st := StyleBoxTexture.new()
	st.texture = gtex
	st.content_margin_left = 6
	st.content_margin_right = 6
	st.content_margin_top = 4
	st.content_margin_bottom = 4
	face.add_theme_stylebox_override("panel", st)
	face.add_child(content)
	return face


# --- Looking inside the graveyard and exile piles -------------------------------------------------------------

var _pile_overlay: ColorRect


## Click a Graveyard or Exile count (yours or the rival's) to see every card in it. Your own cards you can play from
## the pile (flashback, "you may play it this turn" ...) glow gold; click one to choose how.
func _on_view_pile(zone_id: int, is_you: bool) -> void:
	var v = _board()
	if v == null:
		return
	var owner: Dictionary = v.you if is_you else v.rival
	var is_gy: bool = zone_id == EngineEnums.ZoneId.GRAVEYARD
	var is_hand: bool = zone_id == EngineEnums.ZoneId.HAND
	var cards: Array = owner.get("hand" if is_hand else "graveyard_cards" if is_gy else "exile_cards", [])
	var who := "Your" if is_you else "%s's" % str(owner.get("name", "Rival"))
	_open_pile_viewer("%s %s" % [who, "hand" if is_hand else "graveyard" if is_gy else "exile"], cards, is_you)


func _close_pile_viewer() -> void:
	if _pile_overlay != null:
		_pile_overlay.queue_free()
		_pile_overlay = null


func _open_pile_viewer(title: String, cards: Array, is_you: bool) -> void:
	_close_pile_viewer()
	_pile_overlay = ColorRect.new()
	_pile_overlay.color = Color(0, 0, 0, 0.62)
	_pile_overlay.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	_pile_overlay.z_index = 110
	_pile_overlay.mouse_filter = Control.MOUSE_FILTER_STOP
	_pile_overlay.gui_input.connect(func(ev: InputEvent) -> void:
		var mb := ev as InputEventMouseButton
		if mb != null and mb.pressed and mb.button_index == MOUSE_BUTTON_LEFT:
			_close_pile_viewer()
	)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(PRESET_FULL_RECT)
	center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_pile_overlay.add_child(center)
	var panel := PanelContainer.new()
	panel.custom_minimum_size = Vector2(980, 620)
	panel.mouse_filter = Control.MOUSE_FILTER_STOP
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var head := HBoxContainer.new()
	var lab := Label.new()
	lab.text = "%s  (%d)" % [title, cards.size()]
	lab.add_theme_font_size_override("font_size", 22)
	lab.add_theme_color_override("font_color", GOLD)
	lab.size_flags_horizontal = SIZE_EXPAND_FILL
	head.add_child(lab)
	var close := Button.new()
	close.text = "✕  Close"
	close.pressed.connect(_close_pile_viewer)
	head.add_child(close)
	col.add_child(head)
	if cards.is_empty():
		var none := Label.new()
		none.text = "Nothing here."
		none.add_theme_color_override("font_color", MUTED)
		col.add_child(none)
	else:
		var scroll := ScrollContainer.new()
		scroll.size_flags_vertical = SIZE_EXPAND_FILL
		scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
		col.add_child(scroll)
		var grid := GridContainer.new()
		grid.columns = 6
		grid.add_theme_constant_override("h_separation", 10)
		grid.add_theme_constant_override("v_separation", 10)
		scroll.add_child(grid)
		for card in cards:
			grid.add_child(_pile_card(card as Dictionary, is_you))
	add_child(_pile_overlay)


## One card in the pile viewer: its face (or a card back for a hidden hideaway card), glowing if you can play it.
func _pile_card(card: Dictionary, is_you: bool) -> Control:
	var size := Vector2(130, 182)
	var b := Button.new()
	b.custom_minimum_size = size
	b.clip_contents = true
	var plain := StyleBoxEmpty.new()
	for sname in ["normal", "hover", "pressed", "focus"]:
		b.add_theme_stylebox_override(sname, plain)
	var hidden: bool = bool(card.get("hidden", false)) or (not is_you and bool(card.get("hideaway", false)))
	if hidden:
		var back := _card_back()
		var pic := TextureRect.new()
		pic.texture = back
		pic.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
		pic.stretch_mode = TextureRect.STRETCH_SCALE
		pic.texture_filter = CanvasItem.TEXTURE_FILTER_LINEAR_WITH_MIPMAPS
		pic.mouse_filter = Control.MOUSE_FILTER_IGNORE
		pic.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		b.add_child(pic)
		b.tooltip_text = "Exiled face down: only the player who may look at it can see it."
		return b
	var face := _make_card_face(card, size)
	face.mouse_filter = Control.MOUSE_FILTER_IGNORE
	face.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	b.add_child(face)
	b.mouse_entered.connect(_on_dialog_option_hover.bind(card.duplicate()))
	b.mouse_exited.connect(_on_unhover_card)
	var cid := str(card.get("id", ""))
	## (a card of the rival's you may play - "exile the top card of target opponent's library. You may play it this turn" - glows too)
	var playable: bool = bool(card.get("playable", false))
	if is_you and not playable and session != null and session.engine != null and not _is_guest():
		playable = session.can_use(int(cid))
	var frame := Panel.new()
	frame.mouse_filter = Control.MOUSE_FILTER_IGNORE
	frame.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	var fs := StyleBoxFlat.new()
	fs.draw_center = false
	fs.set_corner_radius_all(6)
	fs.set_border_width_all(4 if playable else 1)
	fs.border_color = PLAYABLE_GOLD if playable else Color(0, 0, 0, 0.6)
	if playable:
		fs.shadow_color = Color(1.0, 0.84, 0.18, 0.5)
		fs.shadow_size = 8
	frame.add_theme_stylebox_override("panel", fs)
	b.add_child(frame)
	if playable:
		b.tooltip_text = "You can play this from here. Click to choose how."
	if is_you or playable or _is_guest():
		b.pressed.connect(_on_pile_card_clicked.bind(cid))
	## Right-click: inspect it (and its menu, for your own cards).
	b.gui_input.connect(_on_hand_chip_input.bind(cid))
	return b


func _on_pile_card_clicked(cid: String) -> void:
	if _is_guest():
		_close_pile_viewer()
		_client_net("menu", {"id": int(cid)})
		return
	if session == null or session.engine == null:
		return
	var entries: Array = session.card_menu(int(cid))
	if entries.is_empty():
		_set_status("Nothing can be done with that card right now.")
		return
	var card: Dictionary = _board().find_card(cid)
	_close_pile_viewer()
	_open_card_menu(int(cid), entries, str(card.get("name", "Card")), "Choose how to play it")
