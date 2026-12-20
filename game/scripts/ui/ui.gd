class_name UI
## Small helpers to build the (code-only) user interface with one consistent theme.

static var _theme: Theme


static func theme() -> Theme:
	if _theme:
		return _theme
	var t := Theme.new()
	t.default_font_size = 17
	var panel := _box(Color(Pal.CREAM, 0.96), 14, Pal.SAND, 2)
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	var btn := _box(Pal.TURQUOISE, 10, Pal.TURQUOISE_DARK, 2)
	btn.content_margin_left = 14
	btn.content_margin_right = 14
	btn.content_margin_top = 7
	btn.content_margin_bottom = 7
	var btn_h := btn.duplicate()
	btn_h.bg_color = Pal.TURQUOISE.lightened(0.15)
	var btn_p := btn.duplicate()
	btn_p.bg_color = Pal.TURQUOISE_DARK
	var btn_d := btn.duplicate()
	btn_d.bg_color = Color(Pal.STONE, 0.5)
	btn_d.border_color = Pal.STONE
	var btn_f := btn.duplicate()
	btn_f.border_color = Pal.INK
	btn_f.bg_color = Color(0, 0, 0, 0)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", Pal.INK)
	t.set_color("font_hover_color", "Button", Pal.INK)
	t.set_color("font_pressed_color", "Button", Pal.CREAM)
	t.set_color("font_disabled_color", "Button", Pal.SLATE)
	t.set_color("font_color", "Label", Pal.INK)
	t.set_color("default_color", "RichTextLabel", Pal.INK)
	t.set_color("font_color", "CheckBox", Pal.INK)
	t.set_color("font_color", "OptionButton", Pal.INK)
	t.set_color("font_color", "LineEdit", Pal.INK)
	t.set_color("font_color", "TabContainer", Pal.INK)
	var le := _box(Color.WHITE, 8, Pal.SAND, 2)
	le.content_margin_left = 8
	le.content_margin_right = 8
	le.content_margin_top = 5
	le.content_margin_bottom = 5
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", _box(Color.WHITE, 8, Pal.TURQUOISE_DARK, 2))
	t.set_stylebox("normal", "TextEdit", le)
	var tab := _box(Pal.SAND_LIGHT, 10, Pal.SAND, 2)
	tab.content_margin_left = 14
	tab.content_margin_right = 14
	tab.content_margin_top = 6
	tab.content_margin_bottom = 6
	var tab_sel := tab.duplicate()
	tab_sel.bg_color = Pal.TURQUOISE
	t.set_stylebox("tab_unselected", "TabContainer", tab)
	t.set_stylebox("tab_hovered", "TabContainer", tab)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("panel", "TabContainer", _box(Color(Pal.CREAM, 0.0), 0, Pal.SAND, 0))
	t.set_color("font_unselected_color", "TabContainer", Pal.INK)
	t.set_color("font_selected_color", "TabContainer", Pal.INK)
	t.set_color("font_hovered_color", "TabContainer", Pal.INK)
	t.set_stylebox("normal", "OptionButton", btn)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	var sb_grabber := _box(Pal.TURQUOISE_DARK, 6, Pal.TURQUOISE_DARK, 0)
	t.set_stylebox("grabber", "VScrollBar", sb_grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grabber)
	t.set_stylebox("scroll", "VScrollBar", _box(Color(Pal.SAND, 0.5), 6, Pal.SAND, 0))
	var slider := _box(Pal.SAND, 4, Pal.SAND, 0)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", _box(Pal.TURQUOISE, 4, Pal.TURQUOISE, 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Pal.TURQUOISE, 4, Pal.TURQUOISE, 0))
	var tip := _box(Pal.INK, 8, Pal.INK, 0)
	tip.content_margin_left = 8
	tip.content_margin_right = 8
	tip.content_margin_top = 4
	tip.content_margin_bottom = 4
	t.set_stylebox("panel", "TooltipPanel", tip)
	t.set_color("font_color", "TooltipLabel", Pal.CREAM)
	_theme = t
	return t


static func _box(bg: Color, radius: int, border: Color, bw: int) -> StyleBoxFlat:
	var s := StyleBoxFlat.new()
	s.bg_color = bg
	s.set_corner_radius_all(radius)
	s.border_color = border
	s.set_border_width_all(bw)
	s.content_margin_left = 12
	s.content_margin_right = 12
	s.content_margin_top = 10
	s.content_margin_bottom = 10
	return s


static func box(bg: Color, radius := 10, border := Color(0, 0, 0, 0), bw := 0) -> StyleBoxFlat:
	return _box(bg, radius, border, bw)


static func label(text: String, size := 17, color := Pal.INK, wrap := false) -> Label:
	var l := Label.new()
	l.text = text
	l.add_theme_font_size_override("font_size", size)
	l.add_theme_color_override("font_color", color)
	if wrap:
		l.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return l


static func title(text: String) -> Label:
	return label(text, 26, Pal.INK)


static func rich(bbcode: String, size := 16) -> RichTextLabel:
	var r := RichTextLabel.new()
	r.bbcode_enabled = true
	r.text = bbcode
	r.fit_content = true
	r.scroll_active = false
	r.add_theme_font_size_override("normal_font_size", size)
	r.add_theme_font_size_override("bold_font_size", size)
	r.add_theme_color_override("default_color", Pal.INK)
	r.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	return r


static func button(text: String, cb: Callable = Callable(), size := 17) -> Button:
	var b := Button.new()
	b.text = text
	b.add_theme_font_size_override("font_size", size)
	b.focus_mode = Control.FOCUS_NONE
	if cb.is_valid():
		b.pressed.connect(func():
			Sfx.play("click")
			cb.call())
	return b


static func accent(b: Button, col: Color) -> Button:
	var s := _box(col, 10, col.darkened(0.2), 2)
	s.content_margin_left = 14
	s.content_margin_right = 14
	s.content_margin_top = 7
	s.content_margin_bottom = 7
	b.add_theme_stylebox_override("normal", s)
	var h := s.duplicate()
	h.bg_color = col.lightened(0.15)
	b.add_theme_stylebox_override("hover", h)
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func panel(bg := Color(Pal.CREAM, 0.96)) -> PanelContainer:
	var p := PanelContainer.new()
	p.add_theme_stylebox_override("panel", _box(bg, 14, Pal.SAND, 2))
	return p


static func scroll(child: Control, min_h := 200) -> ScrollContainer:
	var s := ScrollContainer.new()
	s.horizontal_scroll_mode = ScrollContainer.SCROLL_MODE_DISABLED
	s.custom_minimum_size.y = min_h
	s.size_flags_vertical = Control.SIZE_EXPAND_FILL
	child.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	s.add_child(child)
	return s


static func spacer(h := true) -> Control:
	var c := Control.new()
	if h:
		c.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	else:
		c.size_flags_vertical = Control.SIZE_EXPAND_FILL
	return c


static func clear(n: Node) -> void:
	for c in n.get_children():
		c.queue_free()


## Full-screen dimmed layer with a centred panel; returns [root Control, content VBox].
static func modal(parent: Node, width := 620, title_text := "") -> Array:
	var root := Control.new()
	root.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.mouse_filter = Control.MOUSE_FILTER_STOP
	root.theme = theme()
	var dim := ColorRect.new()
	dim.color = Color(0.1, 0.15, 0.18, 0.45)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(dim)
	var center := CenterContainer.new()
	center.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	root.add_child(center)
	var p := panel()
	p.custom_minimum_size.x = width
	center.add_child(p)
	var v := vbox(10)
	p.add_child(v)
	if title_text != "":
		v.add_child(title(title_text))
	parent.add_child(root)
	return [root, v]


static func stars(n: int, of := 3) -> String:
	var s := ""
	for i in of:
		s += "★" if i < n else "☆"
	return s


static func time_text(sec: float) -> String:
	sec = maxf(sec, 0.0)
	return "%d:%02d" % [int(sec) / 60, int(sec) % 60]


## Pins a control to an anchor point of its parent (0..1 on each axis) with a pixel offset
## and size; robust against the parent not being laid out yet.
static func place(c: Control, anchor: Vector2, ofs: Vector2, sz: Vector2) -> void:
	c.anchor_left = anchor.x
	c.anchor_right = anchor.x
	c.anchor_top = anchor.y
	c.anchor_bottom = anchor.y
	c.offset_left = ofs.x
	c.offset_top = ofs.y
	c.offset_right = ofs.x + sz.x
	c.offset_bottom = ofs.y + sz.y
