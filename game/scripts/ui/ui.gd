class_name UI
## Small helpers to build the (code-only) user interface with one consistent theme.

static var _theme: Theme
const BTN := Color("eef2f4")     # neutral button / field background


static func theme() -> Theme:
	if _theme:
		return _theme
	## Flat, light look: white rounded cards with a soft shadow, borderless buttons, big touch targets.
	var t := Theme.new()
	t.default_font = ThemeDB.fallback_font
	t.default_font_size = 17
	var panel := _box(Color(1, 1, 1, 0.94), 18, Color(0, 0, 0, 0), 0)
	panel.shadow_color = Color(0.1, 0.2, 0.25, 0.14)
	panel.shadow_size = 10
	panel.shadow_offset = Vector2(0, 3)
	panel.content_margin_left = 14
	panel.content_margin_right = 14
	panel.content_margin_top = 12
	panel.content_margin_bottom = 12
	t.set_stylebox("panel", "PanelContainer", panel)
	t.set_stylebox("panel", "Panel", panel)
	t.set_stylebox("panel", "PopupPanel", panel)
	var btn := _box(BTN, 12, Color(0, 0, 0, 0), 0)
	btn.content_margin_left = 16
	btn.content_margin_right = 16
	btn.content_margin_top = 9
	btn.content_margin_bottom = 9
	var btn_h := btn.duplicate()
	btn_h.bg_color = BTN.darkened(0.05)
	var btn_p := btn.duplicate()
	btn_p.bg_color = Pal.TURQUOISE_DARK
	var btn_d := btn.duplicate()
	btn_d.bg_color = Color(BTN, 0.5)
	var btn_f := btn.duplicate()
	btn_f.bg_color = Color(0, 0, 0, 0)
	btn_f.border_color = Color(Pal.TURQUOISE_DARK, 0.6)
	btn_f.set_border_width_all(2)
	t.set_stylebox("normal", "Button", btn)
	t.set_stylebox("hover", "Button", btn_h)
	t.set_stylebox("pressed", "Button", btn_p)
	t.set_stylebox("hover_pressed", "Button", btn_p)
	t.set_stylebox("disabled", "Button", btn_d)
	t.set_stylebox("focus", "Button", btn_f)
	t.set_color("font_color", "Button", Pal.INK)
	t.set_color("font_hover_color", "Button", Pal.INK)
	t.set_color("font_focus_color", "Button", Pal.INK)
	t.set_color("font_pressed_color", "Button", Color.WHITE)
	t.set_color("font_hover_pressed_color", "Button", Color.WHITE)
	t.set_color("font_disabled_color", "Button", Color(Pal.SLATE, 0.5))
	t.set_color("font_color", "Label", Pal.INK)
	t.set_color("default_color", "RichTextLabel", Pal.INK)
	t.set_color("font_color", "CheckBox", Pal.INK)
	t.set_color("font_color", "OptionButton", Pal.INK)
	t.set_color("font_color", "LineEdit", Pal.INK)
	t.set_color("font_color", "TabContainer", Pal.INK)
	var le := _box(BTN, 10, Color(0, 0, 0, 0), 0)
	le.content_margin_left = 10
	le.content_margin_right = 10
	le.content_margin_top = 7
	le.content_margin_bottom = 7
	t.set_stylebox("normal", "LineEdit", le)
	t.set_stylebox("focus", "LineEdit", _box(Color.WHITE, 10, Pal.TURQUOISE_DARK, 2))
	t.set_stylebox("normal", "TextEdit", le)
	var tab := _box(BTN, 12, Color(0, 0, 0, 0), 0)
	tab.content_margin_left = 16
	tab.content_margin_right = 16
	tab.content_margin_top = 8
	tab.content_margin_bottom = 8
	var tab_sel := tab.duplicate()
	tab_sel.bg_color = Pal.TURQUOISE_DARK
	t.set_stylebox("tab_unselected", "TabContainer", tab)
	t.set_stylebox("tab_hovered", "TabContainer", tab)
	t.set_stylebox("tab_selected", "TabContainer", tab_sel)
	t.set_stylebox("panel", "TabContainer", _box(Color(0, 0, 0, 0), 0, Color(0, 0, 0, 0), 0))
	t.set_color("font_unselected_color", "TabContainer", Pal.INK)
	t.set_color("font_selected_color", "TabContainer", Color.WHITE)
	t.set_color("font_hovered_color", "TabContainer", Pal.INK)
	t.set_stylebox("normal", "OptionButton", btn)
	t.set_stylebox("hover", "OptionButton", btn_h)
	t.set_stylebox("pressed", "OptionButton", btn_p)
	t.set_stylebox("focus", "OptionButton", btn_f)
	var sb_grabber := _box(Color(Pal.SLATE, 0.35), 6, Color(0, 0, 0, 0), 0)
	t.set_stylebox("grabber", "VScrollBar", sb_grabber)
	t.set_stylebox("grabber_highlight", "VScrollBar", sb_grabber)
	t.set_stylebox("grabber_pressed", "VScrollBar", sb_grabber)
	t.set_stylebox("scroll", "VScrollBar", _box(Color(0, 0, 0, 0), 6, Color(0, 0, 0, 0), 0))
	t.set_stylebox("grabber", "HScrollBar", sb_grabber)
	t.set_stylebox("grabber_highlight", "HScrollBar", sb_grabber)
	t.set_stylebox("grabber_pressed", "HScrollBar", sb_grabber)
	t.set_stylebox("scroll", "HScrollBar", _box(Color(0, 0, 0, 0), 6, Color(0, 0, 0, 0), 0))
	var slider := _box(BTN.darkened(0.06), 4, Color(0, 0, 0, 0), 0)
	slider.content_margin_top = 3
	slider.content_margin_bottom = 3
	t.set_stylebox("slider", "HSlider", slider)
	t.set_stylebox("grabber_area", "HSlider", _box(Pal.TURQUOISE_DARK, 4, Color(0, 0, 0, 0), 0))
	t.set_stylebox("grabber_area_highlight", "HSlider", _box(Pal.TURQUOISE_DARK, 4, Color(0, 0, 0, 0), 0))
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
	var s := _box(col, 12, Color(0, 0, 0, 0), 0)
	s.content_margin_left = 16
	s.content_margin_right = 16
	s.content_margin_top = 9
	s.content_margin_bottom = 9
	b.add_theme_stylebox_override("normal", s)
	var h := s.duplicate()
	h.bg_color = col.lightened(0.1)
	b.add_theme_stylebox_override("hover", h)
	var p := s.duplicate()
	p.bg_color = col.darkened(0.15)
	b.add_theme_stylebox_override("pressed", p)
	var light := col.get_luminance() < 0.62
	for k in ["font_color", "font_hover_color", "font_pressed_color", "font_focus_color"]:
		b.add_theme_color_override(k, Color.WHITE if light else Pal.INK)
	return b


static func vbox(sep := 8) -> VBoxContainer:
	var v := VBoxContainer.new()
	v.add_theme_constant_override("separation", sep)
	return v


static func hbox(sep := 8) -> HBoxContainer:
	var h := HBoxContainer.new()
	h.add_theme_constant_override("separation", sep)
	return h


static func panel(bg := Color(1, 1, 1, 0.94)) -> PanelContainer:
	var p := PanelContainer.new()
	var sb := _box(bg, 18, Color(0, 0, 0, 0), 0)
	sb.shadow_color = Color(0.1, 0.2, 0.25, 0.14)
	sb.shadow_size = 10
	sb.shadow_offset = Vector2(0, 3)
	sb.content_margin_left = 14
	sb.content_margin_right = 14
	sb.content_margin_top = 12
	sb.content_margin_bottom = 12
	p.add_theme_stylebox_override("panel", sb)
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
