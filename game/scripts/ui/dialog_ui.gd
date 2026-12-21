class_name DialogUI
extends Control
## Speech bubbles for the story: one line at a time with a drawn portrait.
## Click / tap / Enter / Space = next line (or finish typing), Esc = skip all.

signal finished

const CPS := 55.0      # characters per second of the typewriter effect

var lines: Array = []
var _i := 0
var _shown := 0.0
var _portrait: Portrait
var _name: Label
var _role: Label
var _text: RichTextLabel
var _next: Button
var _panel: PanelContainer


func setup(l: Array) -> void:
	lines = l


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var dim := ColorRect.new()
	dim.color = Color(Pal.INK, 0.25)
	dim.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	dim.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(dim)
	_panel = UI.panel()
	add_child(_panel)
	var h := UI.hbox(14)
	_panel.add_child(h)
	_portrait = Portrait.new()
	_portrait.custom_minimum_size = Vector2(120, 120)
	h.add_child(_portrait)
	var v := UI.vbox(4)
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(v)
	var nh := UI.hbox(10)
	v.add_child(nh)
	_name = UI.label("", 20)
	nh.add_child(_name)
	_role = UI.label("", 14, Pal.SLATE)
	_role.size_flags_vertical = Control.SIZE_SHRINK_END
	nh.add_child(_role)
	_text = UI.rich("", 18)
	_text.fit_content = true
	_text.custom_minimum_size.y = 70
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_text)
	var row := UI.hbox(8)
	v.add_child(row)
	var skip := UI.button(tr("Überspringen"), _finish, 14)
	row.add_child(skip)
	row.add_child(UI.spacer())
	_next = UI.accent(UI.button(tr("Weiter ▶"), _advance, 17), Pal.MOSS)
	row.add_child(_next)
	resized.connect(_layout)
	_layout()
	_show_line()


func _layout() -> void:
	var s := size if size.x > 0.0 else get_viewport_rect().size
	var w := minf(860.0, s.x - 24.0)
	_panel.custom_minimum_size = Vector2(w, 0)
	_portrait.custom_minimum_size = Vector2(120, 120) if s.x > 600.0 else Vector2(72, 72)
	_text.custom_minimum_size.x = maxf(w - _portrait.custom_minimum_size.x - 60.0, 120.0)
	_panel.size = Vector2(w, 0)
	_panel.position = Vector2((s.x - w) * 0.5, s.y - 230.0)
	_panel.reset_size()
	_panel.position.y = s.y - _panel.size.y - 18.0


func _show_line() -> void:
	if _i >= lines.size():
		_finish()
		return
	var l: Dictionary = lines[_i]
	var who := str(l.get("who", ""))
	var c := Story.character(who)
	_portrait.who = c
	_portrait.visible = not c.is_empty()
	_portrait.queue_redraw()
	_name.text = tr(c.get("name", "")) if not c.is_empty() else tr("Erzählerin")
	_name.add_theme_color_override("font_color", Color(c.get("color", "2f4550")))
	_role.text = tr(c.get("role", ""))
	_text.text = tr(str(l.text))
	_text.visible_characters = 0
	_shown = 0.0
	_next.text = tr("Weiter ▶") if _i < lines.size() - 1 else tr("Los geht's ▶")
	Sfx.play("click")
	_layout()
	call_deferred("_layout")


func _process(delta: float) -> void:
	var total := _text.get_total_character_count()
	if _text.visible_characters >= 0 and _text.visible_characters < total:
		_shown += delta * CPS
		_text.visible_characters = mini(int(_shown), total)
		if _text.visible_characters >= total:
			_text.visible_characters = -1


func _advance() -> void:
	if _text.visible_characters >= 0:
		_text.visible_characters = -1     # finish typing first
		return
	_i += 1
	_show_line()


func _finish() -> void:
	if is_queued_for_deletion():
		return
	finished.emit()
	queue_free()


func _gui_input(event: InputEvent) -> void:
	if event is InputEventMouseButton and event.pressed and event.button_index == MOUSE_BUTTON_LEFT:
		_advance()
		accept_event()


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventKey and event.pressed and not event.echo:
		if event.keycode in [KEY_ENTER, KEY_KP_ENTER, KEY_SPACE]:
			_advance()
			get_viewport().set_input_as_handled()
		elif event.keycode == KEY_ESCAPE:
			_finish()
			get_viewport().set_input_as_handled()


## A friendly drawn face: skin, hair, eyes, smile and one accessory per character.
class Portrait extends Control:
	var who := {}

	func _draw() -> void:
		if who.is_empty():
			return
		var s := size
		var c := s * 0.5 + Vector2(0, 6)
		var r := minf(s.x, s.y) * 0.34
		var col := Color(who.get("color", "4f9f9c"))
		var skin := Color(who.get("skin", "f2c9a5"))
		var hair := Color(who.get("hair", "6c5a4a"))
		draw_circle(s * 0.5, minf(s.x, s.y) * 0.5, Color(col, 0.25))
		# shoulders (a circle cut off at the bottom edge)
		var sh := PackedVector2Array()
		for i in 25:
			var a := PI + TAU * i / 24.0
			var pt := c + Vector2(0, r * 1.75) + Vector2(cos(a), sin(a)) * r * 1.05
			pt.y = minf(pt.y, s.y)
			sh.append(pt)
		draw_colored_polygon(sh, col)
		# hair behind the head
		var item := str(who.get("item", ""))
		if item == "bun":
			draw_circle(c + Vector2(0, -r * 1.05), r * 0.42, hair)
		if item in ["hat", "glasses", "bun"]:
			draw_circle(c + Vector2(0, -r * 0.08), r * 1.08, hair)
		# face
		draw_circle(c, r, skin)
		# hair fringe
		draw_arc(c, r * 0.98, PI * 1.08, PI * 1.92, 18, hair, r * 0.35)
		# eyes and smile
		var eye := Pal.INK
		draw_circle(c + Vector2(-r * 0.36, -r * 0.05), r * 0.09, eye)
		draw_circle(c + Vector2(r * 0.36, -r * 0.05), r * 0.09, eye)
		draw_circle(c + Vector2(-r * 0.55, r * 0.25), r * 0.13, Color(Pal.CORAL, 0.35))
		draw_circle(c + Vector2(r * 0.55, r * 0.25), r * 0.13, Color(Pal.CORAL, 0.35))
		draw_arc(c + Vector2(0, r * 0.18), r * 0.32, PI * 0.15, PI * 0.85, 12, eye, 2.5)
		match item:
			"cap":
				draw_arc(c + Vector2(0, -r * 0.1), r * 1.0, PI * 1.05, PI * 1.95, 16, col.darkened(0.2), r * 0.42)
				draw_line(c + Vector2(r * 0.2, -r * 0.62), c + Vector2(r * 1.25, -r * 0.5), col.darkened(0.35), r * 0.16)
			"hat":
				draw_line(c + Vector2(-r * 1.35, -r * 0.7), c + Vector2(r * 1.35, -r * 0.7), col.darkened(0.25), r * 0.18)
				draw_rect(Rect2(c + Vector2(-r * 0.75, -r * 1.45), Vector2(r * 1.5, r * 0.75)), col.darkened(0.1))
			"helmet":
				draw_arc(c + Vector2(0, -r * 0.15), r * 1.02, PI, TAU, 18, Color("f2b134"), r * 0.55)
				draw_circle(c + Vector2(0, -r * 1.05), r * 0.16, Color("fff3c4"))
				# beard
				draw_arc(c + Vector2(0, r * 0.25), r * 0.75, PI * 0.1, PI * 0.9, 14, hair, r * 0.3)
			"glasses":
				draw_arc(c + Vector2(-r * 0.36, -r * 0.05), r * 0.24, 0, TAU, 16, Pal.INK, 2.5)
				draw_arc(c + Vector2(r * 0.36, -r * 0.05), r * 0.24, 0, TAU, 16, Pal.INK, 2.5)
				draw_line(c + Vector2(-r * 0.12, -r * 0.05), c + Vector2(r * 0.12, -r * 0.05), Pal.INK, 2.5)
			"bun":
				draw_arc(c + Vector2(-r * 0.36, -r * 0.05), r * 0.22, 0, TAU, 16, Pal.WOOD_DARK, 2.0)
				draw_arc(c + Vector2(r * 0.36, -r * 0.05), r * 0.22, 0, TAU, 16, Pal.WOOD_DARK, 2.0)
