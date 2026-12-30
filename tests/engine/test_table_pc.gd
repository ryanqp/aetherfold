@tool
extends McpTestSuite

## The table's mouse-and-keyboard controls: a card's right-click menu, the docked inspector (keyword notes, every way to use
## the card, greyed out with the reason when it can't be used), the ⚡ mark on permanents with an ability you can use now,
## drag and drop (a hand land onto your side is played, a creature onto the rival's side attacks), the number keys and Esc on
## a choice screen, F1 and the hover notes. Runs the real table scene on a game set up through GameSession.

const Play := preload("res://tests/engine/catalog_play.gd")

var db: CardDatabase


func suite_name() -> String:
	return "table_pc"


func suite_setup(_ctx: Dictionary) -> void:
	db = Play.load_db(["Prodigal Sorcerer", "Llanowar Elves", "Serra Angel", "Grizzly Bears", "Hill Giant", "Lightning Bolt",
		"Forest", "Mountain", "Island", "Jace Beleren"])


func _table_with_session() -> Array:
	var table: Node = (load("res://scenes/table.tscn") as PackedScene).instantiate()
	## (suites run before the scene tree starts, so the table is built by calling _ready by hand; each test frees it)
	table._ready()
	var session := GameSession.new()
	session.match_start = GameSession.MatchStart.MAIN_GAME
	session.engine = Play.new_game(db)
	session.db = db
	session.you_seat = 0
	session.engine.interactive_seats = [0]
	table.session = session
	return [table, session]


func _key(table: Node, keycode: Key) -> void:
	var ev := InputEventKey.new()
	ev.keycode = keycode
	ev.pressed = true
	table._unhandled_input(ev)


func _menu_items(menu: PopupMenu) -> Array:
	var out: Array = []
	for i in menu.item_count:
		if not menu.is_item_separator(i):
			out.append({"text": menu.get_item_text(i), "id": menu.get_item_id(i), "disabled": menu.is_item_disabled(i),
				"tip": menu.get_item_tooltip(i)})
	return out


func _texts(node: Node, out: PackedStringArray = PackedStringArray()) -> PackedStringArray:
	if node is Label:
		out.append((node as Label).text)
	elif node is Button:
		out.append((node as Button).text)
	for c in node.get_children():
		_texts(c, out)
	return out


func _chip_for(table: Node, card_id: String) -> Button:
	for zone in [table.you_zones, table.rival_zones]:
		for key in (zone as Dictionary).keys():
			var row: Variant = (zone as Dictionary)[key]
			if row is Node:
				for c in (row as Node).get_children():
					if c is Button and _chip_id(c as Button) == card_id:
						return c
	return null


## (chips don't store their id; the pressed signal is bound with it)
func _chip_id(b: Button) -> String:
	for conn in b.pressed.get_connections():
		var cb: Callable = conn.get("callable")
		if cb.get_bound_arguments_count() > 0:
			return str(cb.get_bound_arguments()[0])
	return ""


func test_right_click_menu_lists_every_ability_and_greys_out_the_ones_that_cant_be_used() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var sorcerer := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	session.rebuild_view()
	table._refresh()
	var menu: PopupMenu = table._card_context_menu(str(sorcerer.object_id))
	assert_true(menu != null, "the Sorcerer has a menu")
	var items := _menu_items(menu)
	var texts := items.map(func(x: Dictionary) -> String: return str(x.text))
	assert_true(texts.has("Inspect   (I)"), str(texts))
	var ping: Dictionary = {}
	for it in items:
		if str(it.text).contains("damage"):
			ping = it
	assert_false(ping.is_empty(), "its {T} ability is listed: %s" % str(texts))
	assert_false(bool(ping.get("disabled", true)), "and usable now")
	assert_true(str(ping.get("tip", "")).contains("choose 1 target"), "its tooltip says what it needs: " + str(ping.get("tip", "")))
	menu.free()
	## Tapped, the same ability is still listed, greyed out, with the reason.
	sorcerer.tapped = true
	session.rebuild_view()
	table._refresh()
	menu = table._card_context_menu(str(sorcerer.object_id))
	for it2 in _menu_items(menu):
		if str(it2.text).contains("damage"):
			assert_true(bool(it2.disabled), "a tapped Sorcerer can't use {T}")
			assert_true(str(it2.tip) != "", "and the menu says why")
	menu.free()
	table.free()


func test_menu_entry_runs_the_ability() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var sorcerer := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	session.rebuild_view()
	table._refresh()
	var menu: PopupMenu = table._card_context_menu(str(sorcerer.object_id))
	var picked := -1
	for it in _menu_items(menu):
		if str(it.text).contains("damage"):
			picked = int(it.id)
	assert_true(picked >= 0, "the ability is in the menu")
	menu.id_pressed.emit(picked)
	menu.free()
	assert_eq(str(session.prompt_for(0).get("kind", "")), "target", "using it asks for its target")
	assert_true(table._choice_dialog != null and table._choice_dialog.docked, "the target list docks at the side")
	table.free()


func test_a_hand_land_can_be_played_from_its_menu() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var forest := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Forest")
	session.rebuild_view()
	table._refresh()
	var menu: PopupMenu = table._card_context_menu(str(forest.object_id))
	var items := _menu_items(menu)
	var play_id := -1
	for it in items:
		if str(it.text) == "Play this land":
			play_id = int(it.id)
	assert_true(play_id >= 0, "a land in your hand can be played from its menu: %s" % str(items))
	menu.id_pressed.emit(play_id)
	menu.free()
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Forest"), 1, "the Forest was played")
	table.free()


func test_the_rivals_cards_can_be_inspected_but_not_used() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var theirs := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	session.rebuild_view()
	table._refresh()
	var menu: PopupMenu = table._card_context_menu(str(theirs.object_id))
	var texts := _menu_items(menu).map(func(x: Dictionary) -> String: return str(x.text))
	assert_eq(texts, ["Inspect   (I)"], "only Inspect on the rival's card")
	menu.free()
	table.free()


func test_inspector_docks_at_the_side_with_keyword_notes_and_actions() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var angel := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	var sorcerer := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	session.rebuild_view()
	table._refresh()
	table._inspect(str(angel.object_id))
	var insp: CardInspector = table._inspector
	assert_true(insp != null, "the inspector opened")
	assert_eq(insp.anchor_left, 1.0, "docked at the right edge (not over the middle of the board)")
	assert_eq(insp.mouse_filter, Control.MOUSE_FILTER_STOP, "it takes its own clicks")
	var all := "\n".join(_texts(insp))
	assert_true(all.contains("Serra Angel"), "its name")
	assert_true(all.contains("Flying (CR 702.9): Can be blocked only by creatures with flying or reach."), "flying explained: " + all)
	assert_true(all.contains("Vigilance (CR"), "vigilance explained")
	## Switch to the Sorcerer: its ability is a button that works.
	table._inspect(str(sorcerer.object_id))
	insp = table._inspector
	assert_eq(insp.card_id, str(sorcerer.object_id))
	var used := false
	for b in insp.find_children("*", "Button", true, false):
		if (b as Button).text.contains("damage"):
			assert_false((b as Button).disabled, "usable now")
			(b as Button).pressed.emit()
			used = true
	assert_true(used, "the ability is a button in the inspector")
	assert_eq(str(session.prompt_for(0).get("kind", "")), "target", "pressing it activates the ability (asks for a target)")
	## Esc closes the inspector first, before it cancels anything else.
	_key(table, KEY_ESCAPE)
	assert_true(table._inspector == null, "Esc closed the inspector")
	assert_eq(str(session.prompt_for(0).get("kind", "")), "target", "and left the target choice open")
	table.free()


func test_inspector_follows_the_board_and_closes_when_the_card_is_gone() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	session.rebuild_view()
	table._refresh()
	table._inspect(str(bears.object_id))
	assert_true(table._inspector != null)
	bears.counters["+1/+1"] = 1
	session.rebuild_view()
	table._refresh()
	assert_true(table._inspector != null and table._inspector.card_id == str(bears.object_id), "still open while the card is there")
	assert_true("\n".join(_texts(table._inspector)).contains("+1/+1"), "and shows its counter")
	var moved: GameObject = engine.state.zones.move(bears.object_id, EngineEnums.ZoneId.GRAVEYARD)
	assert_true(moved != null and moved.object_id != bears.object_id, "a card that changes zones is a new object (CR 400.7)")
	session.rebuild_view()
	table._refresh()
	assert_true(table._inspector == null, "the inspector closed: the card it showed is gone")
	table.free()


func test_I_inspects_the_selected_card_and_says_so_when_none_is() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var angel := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Serra Angel")
	session.rebuild_view()
	table._refresh()
	_key(table, KEY_I)
	assert_true(table._inspector == null, "nothing selected: nothing to inspect")
	session.selected_id = str(angel.object_id)
	session.rebuild_view()
	table._refresh()
	_key(table, KEY_I)
	assert_true(table._inspector != null and table._inspector.card_id == str(angel.object_id), "I inspected the selected card")
	table.free()


func test_active_abilities_are_marked() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var sorcerer := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	var elves := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var tapped := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Prodigal Sorcerer")
	tapped.tapped = true
	session.rebuild_view()
	table._refresh()
	assert_true(table._active_ids.has(str(sorcerer.object_id)), "an untapped Sorcerer can ping now")
	assert_false(table._active_ids.has(str(tapped.object_id)), "a tapped one can't")
	assert_false(table._active_ids.has(str(elves.object_id)), "a plain mana ability is paid with automatically, so it isn't marked")
	var chip := _chip_for(table, str(sorcerer.object_id))
	assert_true(chip != null, "the Sorcerer is drawn")
	if chip != null:
		var marked := false
		for c in chip.get_children():
			if c is Label and (c as Label).text == "⚡":
				marked = true
		assert_true(marked, "its chip carries the ⚡ mark")
		assert_true(chip.tooltip_text.begins_with("⚡ Has an ability you can use now"), chip.tooltip_text)
	var tchip := _chip_for(table, str(tapped.object_id))
	if tchip != null:
		for c2 in tchip.get_children():
			assert_false(c2 is Label and (c2 as Label).text == "⚡", "no mark on the tapped one")
	table.free()


func test_drag_a_land_from_hand_onto_your_side_plays_it() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var forest := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Forest")
	session.rebuild_view()
	table._refresh()
	var card: Dictionary = table._board().find_card(str(forest.object_id))
	var data: Variant = table._drag_card(Vector2.ZERO, card, "hand")
	assert_eq(data, {"aetherfold": "hand", "id": str(forest.object_id)}, "a hand card can be picked up")
	assert_false(table._can_drop_on(Vector2.ZERO, data, "rival"), "not onto the rival's side")
	assert_false(table._can_drop_on(Vector2.ZERO, {"text": "x"}, "you"), "other drags are refused")
	assert_true(table._can_drop_on(Vector2.ZERO, data, "you"), "onto your side")
	table._drop_on(Vector2.ZERO, data, "you")
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Forest"), 1, "the Forest was played")
	table.free()


func test_drag_a_creature_onto_the_rivals_side_attacks_with_it() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var sick := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	sick.summoned_this_turn = true
	session.rebuild_view()
	table._refresh()
	var v = table._board()
	assert_true(table._drag_card(Vector2.ZERO, v.find_card(str(sick.object_id)), "battlefield") == null,
		"a creature that can't attack can't be dragged to attack")
	var data: Variant = table._drag_card(Vector2.ZERO, v.find_card(str(bears.object_id)), "battlefield")
	assert_eq(data, {"aetherfold": "battlefield", "id": str(bears.object_id)})
	assert_false(table._can_drop_on(Vector2.ZERO, data, "you"), "not onto your own side")
	table._drop_on(Vector2.ZERO, data, "rival")
	assert_true(session.choosing_attackers, "the attack began")
	assert_true(table._pending_attackers.has(str(bears.object_id)), "with the Bears")
	## A, the keyboard: send the attack.
	var before := Play.life(engine, 1)
	_key(table, KEY_A)
	assert_eq(Play.life(engine, 1), before - 2, "the Bears hit for 2")
	table.free()


func test_picked_creatures_attack_the_planeswalker_you_click() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var giant := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Hill Giant")
	var elf := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Llanowar Elves")
	var jace := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Jace Beleren")
	jace.counters["loyalty"] = 6
	session.rebuild_view()
	table._refresh()
	var j := str(jace.object_id)
	## Bears by double-click, then a click on Jace.
	table._on_card_double_click(str(bears.object_id))
	table._on_select(j)
	assert_eq(table._attack_aims, {str(bears.object_id): j})
	## The Giant is dragged onto Jace; the Elves stay on the player.
	var data: Variant = table._drag_card(Vector2.ZERO, table._board().find_card(str(giant.object_id)), "battlefield")
	assert_true(table._can_drop_on(Vector2.ZERO, data, "rival", j))
	table._drop_on(Vector2.ZERO, data, "rival", j)
	table._on_card_double_click(str(elf.object_id))
	assert_eq(table._attack_aims.size(), 2)
	## A second click on Jace takes them back, a third sends everything.
	table._on_select(j)
	assert_eq(table._attack_aims.size(), 3, "the Elves had nothing yet: they go too")
	table._on_select(j)
	assert_eq(table._attack_aims.size(), 0)
	table._drop_on(Vector2.ZERO, data, "rival", j)
	assert_eq(table._attack_aims, {str(giant.object_id): j})
	_key(table, KEY_A)
	assert_eq(int(jace.counters["loyalty"]), 3, "the Giant hit Jace for 3")
	assert_eq(Play.life(engine, 1), 37, "the Bears and the Elves hit the player")
	assert_eq(table._attack_aims.size(), 0)
	table.free()


func test_a_guests_attack_on_a_planeswalker_runs_on_the_host() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	var jace := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Jace Beleren")
	jace.counters["loyalty"] = 6
	Play.to_step(engine, EngineEnums.Step.DECLARE_ATTACKERS)
	table.apply_net_action("attack_with", {"ids": [bears.object_id], "at": {bears.object_id: jace.object_id}}, 0)
	assert_eq(int(jace.counters["loyalty"]), 4)
	assert_eq(Play.life(engine, 1), 40)
	table.free()


## CR 723: whoever controls the other player plays that player's side of the table; the controlled player only watches.
func test_a_guest_who_controls_the_host_plays_the_hosts_cards() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	session.skip_ai = true
	engine.interactive_seats = [0, 1]
	RulesEngine.Puppets.take(engine, 0, 1, "TURN")
	table._refresh()
	assert_eq(session.you_seat, 0)
	assert_false(session.can_play(), "the host watches")
	var land := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Forest")
	table.apply_net_action("play", {"id": land.object_id, "zone": "hand", "kind": "land"}, 1)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.BATTLEFIELD, 0, "Forest"), 1, "the guest played it")
	var plain: Dictionary = session.view_for_guest().to_plain_for_remote()
	assert_eq(int(plain["rival"]["seat"]), 0, "the guest sees the table from the host's side")
	for c in plain["you"]["hand"]:
		assert_true(bool((c as Dictionary).get("hidden", false)))
	assert_true((plain["rival"]["hand"] as Array).all(func(c: Dictionary) -> bool: return not bool(c.get("hidden", false))), "with the cards the host can see")
	table.apply_net_action("end_turn", {}, 1)
	assert_eq(engine.state.active_player_id, 1)
	assert_true(session.can_play(), "over with the turn")
	table.free()


func test_a_guest_the_host_controls_only_watches() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	session.skip_ai = true
	engine.interactive_seats = [0, 1]
	RulesEngine.Puppets.order(engine, 1, 0, "TURN")
	session.end_you_turn()
	table._refresh()
	assert_eq(engine.state.active_player_id, 1)
	assert_eq(session.you_seat, 1, "the host's table shows the guest's side")
	table.apply_net_action("end_turn", {}, 1)
	assert_eq(engine.state.active_player_id, 1, "the guest can't end the turn")
	var plain: Dictionary = session.view_for_guest().to_plain_for_remote()
	assert_eq(int(plain["rival"]["seat"]), 1)
	assert_true((plain.get("rival_prompt", {}) as Dictionary).is_empty())
	session.end_you_turn()
	table._refresh()
	assert_eq(engine.state.active_player_id, 0)
	assert_eq(session.you_seat, 0)
	table.free()


func test_number_keys_pick_on_a_choice_screen_and_esc_cancels() -> void:
	var dlg := ChoiceDialog.new()
	var got: Array = []
	dlg.picked.connect(func(v: Variant) -> void: got.append(v))
	var cancels: Array = []
	dlg.cancelled.connect(func() -> void: cancels.append(true))
	dlg.show_choices("Pick", "", [
		{"label": "Can't", "value": "a", "disabled": true, "detail": "why"},
		{"label": "First", "value": "b"},
		{"label": "Second", "value": "c"},
	])
	assert_false(dlg.press_cancel(), "no cancel button: Esc does nothing")
	assert_true(dlg.pick_number(1), "2 picks the second option that can be picked")
	assert_eq(got, ["c"])
	assert_false(dlg.pick_number(5), "there is no sixth")
	var buttons: Array = dlg.find_children("*", "Button", true, false)
	var shown := buttons.map(func(b: Button) -> String: return b.text.split("\n")[0])
	assert_eq(shown, ["Can't", "1  First", "2  Second"], "the key numbers are shown on the options that can be picked")
	dlg.show_choices("Pick", "", [{"label": "Only", "value": 1}], "Cancel")
	assert_true(dlg.press_cancel(), "Esc presses Cancel")
	assert_eq(cancels.size(), 1)
	dlg.free()


func test_number_key_picks_a_target_on_the_table() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	var session: GameSession = pair[1]
	var engine := session.engine
	var bears := Play.put(engine, db, 1, EngineEnums.ZoneId.BATTLEFIELD, "Grizzly Bears")
	Play.put(engine, db, 0, EngineEnums.ZoneId.BATTLEFIELD, "Mountain")
	var bolt := Play.put(engine, db, 0, EngineEnums.ZoneId.HAND, "Lightning Bolt")
	session.rebuild_view()
	assert_true(session.cast_auto(0, bolt.object_id).ok)
	table._refresh()
	var prompt := session.prompt_for(0)
	assert_eq(str(prompt.get("kind", "")), "target")
	var first: Dictionary = (prompt.get("options", []) as Array)[0]
	var lives := Play.life(engine, 0) + Play.life(engine, 1)
	_key(table, KEY_1)
	assert_true(str(session.prompt_for(0).get("kind", "")) != "target", "1 chose a target")
	Play.resolve(engine)
	assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 0, "Lightning Bolt"), 1, "the Bolt was cast and resolved")
	## The first option got the 3 damage.
	if str(first.get("target_kind", "")) == "player":
		assert_eq(Play.life(engine, 0) + Play.life(engine, 1), lives - 3, "option 1 (%s) lost 3 life" % str(first.label))
	else:
		assert_eq(int(first.value), bears.object_id, "the only creature")
		assert_eq(Play.count_in(engine, EngineEnums.ZoneId.GRAVEYARD, 1, "Grizzly Bears"), 1, "option 1 (the Bears) died")
	table.free()


func test_f1_shows_the_shortcuts_and_esc_or_f1_hides_them() -> void:
	var pair := _table_with_session()
	var table: Node = pair[0]
	_key(table, KEY_F1)
	assert_true(table._shortcut_help != null, "F1 shows the shortcuts")
	var all := "\n".join(_texts(table._shortcut_help))
	for row in table.SHORTCUTS:
		assert_true(all.contains(str(row[0])), "lists %s" % str(row[0]))
	assert_eq((table._shortcut_help as Control).mouse_filter, Control.MOUSE_FILTER_IGNORE, "it doesn't block the board")
	_key(table, KEY_ESCAPE)
	assert_true(table._shortcut_help == null, "Esc hides them")
	_key(table, KEY_F1)
	_key(table, KEY_F1)
	assert_true(table._shortcut_help == null, "F1 again hides them")
	table.free()


func test_hover_notes_explain_keywords_and_flag_unplayed_lines() -> void:
	var script: GDScript = load("res://scripts/table.gd")
	var text: String = script.hover_note_text({"keywords": ["Flying", "Vigilance"], "unsupported": ["Do a strange thing."]})
	assert_true(text.contains("Flying: Can be blocked only by creatures with flying or reach."), text)
	assert_true(text.contains("Vigilance: "), text)
	assert_true(text.contains("⚠ Not played by the game yet: Do a strange thing."), text)
	assert_eq(script.hover_note_text({"keywords": []}), "", "nothing to say for a vanilla card")
