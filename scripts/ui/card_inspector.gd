class_name CardInspector
extends PanelContainer

## A card looked at closely, in a panel docked at the side of the table so the battlefield stays visible and playable:
## the card's picture, its Oracle text, what its keywords do (KeywordDb notes with their CR numbers), every way to play
## or use it (greyed out with the reason when it can't be used now) and any line the game can't carry out yet.
## Opened from a card's right-click menu or with the I key; Esc or the close button closes it. Emits `action_picked(index)`
## for an entry of `actions` (the same list as the card's menu, GameSession.card_menu).

signal closed
signal action_picked(index: int)

const GOLD := Color(0.96, 0.82, 0.35)
const INK := Color(0.93, 0.91, 0.86)
const MUTED := Color(0.66, 0.66, 0.62)
const WARN := Color(1.0, 0.72, 0.18)
const WIDTH := 360.0

var card_id := ""


## `face` is the card's picture (a Control the table makes), `actions` the card-menu entries ({label, detail, disabled}).
func show_card(card: Dictionary, face: Control, actions: Array) -> void:
	for ch in get_children():
		ch.queue_free()
	card_id = str(card.get("id", ""))
	z_index = 90
	mouse_filter = Control.MOUSE_FILTER_STOP
	## Docked at the right edge, full height, a fixed width: it scales with the window like the rest of the table.
	set_anchors_preset(Control.PRESET_RIGHT_WIDE)
	offset_left = -WIDTH - 12
	offset_right = -12
	offset_top = 60
	offset_bottom = -12
	var st := StyleBoxFlat.new()
	st.bg_color = Color(0.035, 0.065, 0.06, 0.96)
	st.border_color = GOLD
	st.set_border_width_all(2)
	st.set_corner_radius_all(10)
	st.content_margin_left = 14
	st.content_margin_right = 14
	st.content_margin_top = 12
	st.content_margin_bottom = 12
	add_theme_stylebox_override("panel", st)
	var scroll := ScrollContainer.new()
	scroll.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	add_child(scroll)
	var col := VBoxContainer.new()
	col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	col.add_theme_constant_override("separation", 8)
	scroll.add_child(col)
	var top := HBoxContainer.new()
	var title := _label(str(card.get("name", "")), 20, GOLD)
	title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(title)
	var close := Button.new()
	close.text = "✕"
	close.tooltip_text = "Close (Esc)"
	close.pressed.connect(func() -> void: closed.emit())
	top.add_child(close)
	col.add_child(top)
	var cost := str(card.get("mana_cost", ""))
	col.add_child(_label(str(card.get("type", "")) + ("   " + cost if cost != "" else ""), 13, MUTED))
	if face != null:
		var holder := CenterContainer.new()
		holder.add_child(face)
		col.add_child(holder)
	var badge := str(card.get("badge", ""))
	if badge != "":
		col.add_child(_label(badge, 13, INK))
	var text := str(card.get("text", ""))
	if text != "":
		col.add_child(_label(text, 14, INK))
	## Keywords, explained (KeywordDb), with the Comprehensive Rules section.
	var kw_lines: PackedStringArray = []
	for kw in card.get("keywords", []):
		var info := KeywordDb.lookup(str(kw))
		if info.is_empty():
			kw_lines.append("• %s" % str(kw))
		else:
			kw_lines.append("• %s (CR %s): %s" % [str(kw), str(info.get("cr", "")), str(info.get("note", ""))])
	if not kw_lines.is_empty():
		col.add_child(_label("Keywords", 15, GOLD))
		col.add_child(_label("\n".join(kw_lines), 13, INK))
	## What can be done with it, and why not when it can't.
	if not actions.is_empty():
		col.add_child(_label("Play or use", 15, GOLD))
		for i in actions.size():
			var e: Dictionary = actions[i]
			var b := Button.new()
			b.text = "%s\n%s" % [str(e.get("label", "")), str(e.get("detail", ""))]
			b.alignment = HORIZONTAL_ALIGNMENT_LEFT
			b.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
			b.custom_minimum_size = Vector2(WIDTH - 40, 0)
			b.disabled = bool(e.get("disabled", false))
			b.tooltip_text = str(e.get("detail", ""))
			var idx := i
			b.pressed.connect(func() -> void: action_picked.emit(idx))
			col.add_child(b)
	var unsupported: Array = card.get("unsupported", [])
	if not unsupported.is_empty():
		col.add_child(_label("Not played by the game yet (do it by hand)", 15, WARN))
		col.add_child(_label("• " + "\n• ".join(PackedStringArray(unsupported)), 13, WARN))


func _label(text: String, size: int, color: Color) -> Label:
	var l := Label.new()
	l.text = text
	l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	l.custom_minimum_size = Vector2(WIDTH - 40, 0)
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	return l
