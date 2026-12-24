class_name ChoiceDialog
extends Control

## A centered pick screen over the table: a title, an optional subtitle and a list of options, each with a
## name and a line of detail. Used for targets, hideaway, discard, colors, creature types and yes/no
## questions. Emits `picked(value)` for an option and `cancelled` for the optional last button.
## An option with "disabled": true is shown greyed out and can't be picked; its detail says why (an ability that can't be
## activated right now, in a card's menu).

signal picked(value)
signal cancelled
## Pointer moved over (or off) an option that stands for a card; `card` is the card dictionary the table can draw.
signal option_hovered(card)
signal option_unhovered

const GOLD := Color(0.96, 0.82, 0.35)
const INK := Color(0.93, 0.91, 0.86)
const MUTED := Color(0.66, 0.66, 0.62)

var signature := ""
## Docked (choosing a target): nothing is dimmed and the list sits at the right edge, so the table stays clickable; the table
## highlights the legal targets and a click on one of them answers too.
var docked := false


var _options: Array = []
var _cancel_text := ""
## Set before show_choices() to put a text box above the list ("Choose a card name"): called with what was typed, it returns the options that
## fit. With nothing typed the list shows the ready-made options.
var finder: Callable = Callable()
const FIND_AT_LEAST := 2
## A list longer than this can be searched by typing.
const LONG_LIST := 20


## Keyboard: the number keys pick the n-th option that can be picked (0-based here; the table maps 1-9). False when there is none.
func pick_number(n: int) -> bool:
	var k := 0
	for o in _options:
		if bool((o as Dictionary).get("disabled", false)):
			continue
		if k == n:
			picked.emit((o as Dictionary).get("value"))
			return true
		k += 1
	return false


## Keyboard: Esc presses the cancel button when the screen has one. False when it can't be cancelled.
func press_cancel() -> bool:
	if _cancel_text == "":
		return false
	cancelled.emit()
	return true


## `faces` are ready-made card pictures (Controls) shown across the top, for questions about specific cards.
func show_choices(title: String, sub: String, options: Array, cancel_text: String = "", faces: Array = []) -> void:
	for ch in get_children():
		ch.queue_free()
	_options = options
	_cancel_text = cancel_text
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE if docked else Control.MOUSE_FILTER_STOP
	z_index = 100
	if not docked:
		var dim := ColorRect.new()
		dim.color = Color(0, 0, 0, 0.55)
		dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
		dim.mouse_filter = Control.MOUSE_FILTER_STOP
		add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_RIGHT_WIDE if docked else Control.PRESET_FULL_RECT)
	if docked:
		center.offset_left = -470
		center.offset_right = -16
		center.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(center)
	var panel := PanelContainer.new()
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.035, 0.065, 0.06, 0.97)
	st.border_color = GOLD
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.content_margin_left = 22
	st.content_margin_right = 22
	st.content_margin_top = 18
	st.content_margin_bottom = 18
	panel.add_theme_stylebox_override("panel", st)
	panel.custom_minimum_size = Vector2(440 if docked else 520, 0)
	center.add_child(panel)
	var col := VBoxContainer.new()
	col.add_theme_constant_override("separation", 10)
	panel.add_child(col)
	var t := Label.new()
	t.text = title
	t.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	t.add_theme_font_size_override("font_size", 22)
	t.add_theme_color_override("font_color", GOLD)
	col.add_child(t)
	if sub != "":
		var s := Label.new()
		s.text = sub
		s.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		s.add_theme_color_override("font_color", MUTED)
		col.add_child(s)
	if not faces.is_empty():
		var row := HBoxContainer.new()
		row.alignment = BoxContainer.ALIGNMENT_CENTER
		row.add_theme_constant_override("separation", 12)
		for f in faces:
			row.add_child(f as Control)
		col.add_child(row)
	var typed: LineEdit = null
	## (a long list - every creature type - gets the box too, and narrows as you type)
	if finder.is_valid() or options.size() > LONG_LIST:
		typed = LineEdit.new()
		typed.placeholder_text = "Type a card's name…" if finder.is_valid() else "Type to find it in the list…"
		typed.clear_button_enabled = true
		typed.custom_minimum_size = Vector2(0, 40)
		col.add_child(typed)
	var scroll := ScrollContainer.new()
	scroll.custom_minimum_size = Vector2(0, 420 if finder.is_valid() else mini(60 + options.size() * 58, 420))
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	col.add_child(scroll)
	var list := VBoxContainer.new()
	list.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	list.add_theme_constant_override("separation", 6)
	scroll.add_child(list)
	_fill(list, options)
	if typed != null:
		typed.text_changed.connect(func(text: String) -> void: _fill(list, _found(text, options)))
		## Enter takes the first card in the list.
		typed.text_submitted.connect(func(text: String) -> void:
			var hits := _found(text, options)
			if not hits.is_empty() and text.strip_edges() != "":
				picked.emit((hits[0] as Dictionary).get("value")))
		typed.call_deferred("grab_focus")
	if cancel_text != "":
		var c := Button.new()
		c.text = cancel_text
		c.custom_minimum_size = Vector2(0, 38)
		c.pressed.connect(func() -> void: cancelled.emit())
		col.add_child(c)


func _found(text: String, options: Array) -> Array:
	var want := text.strip_edges().to_lower()
	if not finder.is_valid():
		return narrowed(want, options)
	return options if want.length() < FIND_AT_LEAST else finder.call(text)


## The options whose name has `want` in it, those that start with it first.
static func narrowed(want: String, options: Array) -> Array:
	if want == "":
		return options
	var first: Array = []
	var then: Array = []
	for o in options:
		var label := str((o as Dictionary).get("label", "")).to_lower()
		if label.begins_with(want):
			first.append(o)
		elif label.contains(want):
			then.append(o)
	return first + then


func _fill(list: VBoxContainer, options: Array) -> void:
	for old in list.get_children():
		old.queue_free()
	_options = options
	if options.is_empty():
		var none := Label.new()
		none.text = "No card has that name." if finder.is_valid() else "Nothing in the list matches."
		none.add_theme_color_override("font_color", MUTED)
		list.add_child(none)
	var shown := 0
	for o in options:
		var ob := _option_button(o)
		## (the first nine pickable options show their number key)
		if not bool((o as Dictionary).get("disabled", false)) and shown < 9:
			shown += 1
			ob.text = "%d  %s" % [shown, ob.text]
		list.add_child(ob)


func _option_button(o: Dictionary) -> Button:
	var b := Button.new()
	var detail := str(o.get("detail", ""))
	b.text = str(o.get("label", "")) if detail == "" else "%s\n%s" % [str(o.get("label", "")), detail]
	b.alignment = HORIZONTAL_ALIGNMENT_LEFT
	b.custom_minimum_size = Vector2(0, 52 if detail != "" else 42)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var n := StyleBoxFlat.new()
	var mine := bool(o.get("mine", true))
	n.bg_color = Color(0.10, 0.15, 0.14) if mine else Color(0.22, 0.12, 0.11)
	n.set_corner_radius_all(6)
	n.content_margin_left = 12
	n.content_margin_right = 12
	b.add_theme_stylebox_override("normal", n)
	var h := n.duplicate() as StyleBoxFlat
	h.bg_color = n.bg_color.lightened(0.18)
	h.border_color = GOLD
	h.set_border_width_all(2)
	b.add_theme_stylebox_override("hover", h)
	b.add_theme_color_override("font_color", INK)
	var card: Variant = o.get("card")
	if card is Dictionary and not (card as Dictionary).is_empty():
		b.mouse_entered.connect(func() -> void: option_hovered.emit(card))
		b.mouse_exited.connect(func() -> void: option_unhovered.emit())
	if bool(o.get("disabled", false)):
		var d := n.duplicate() as StyleBoxFlat
		d.bg_color = Color(0.07, 0.08, 0.08)
		d.border_color = Color(0.25, 0.25, 0.24)
		d.set_border_width_all(1)
		b.add_theme_stylebox_override("disabled", d)
		b.add_theme_color_override("font_disabled_color", MUTED)
		b.disabled = true
		b.mouse_default_cursor_shape = Control.CURSOR_FORBIDDEN
		return b
	var v: Variant = o.get("value")
	b.pressed.connect(func() -> void: picked.emit(v))
	return b
