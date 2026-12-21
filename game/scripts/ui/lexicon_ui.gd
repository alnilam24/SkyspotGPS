extends Control
## In-game lexicon (data/lexicon.json): simple explanations of flight physics with small drawings.

signal closed

var _list: VBoxContainer
var _title: Label
var _text: RichTextLabel
var _diagram: Control
var _current := ""


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(Pal.INK, 0.6)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var panel := UI.panel()
	add_child(panel)
	var s := get_viewport_rect().size
	var w := minf(920.0, s.x - 24.0)
	var h := minf(600.0, s.y - 24.0)
	panel.position = (s - Vector2(w, h)) * 0.5
	panel.size = Vector2(w, h)
	var v := UI.vbox(8)
	panel.add_child(v)
	var top := UI.hbox(8)
	v.add_child(top)
	var t := UI.title(tr("Lexikon"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UI.accent(UI.button(tr("Schließen"), func(): closed.emit(), 16), Pal.MOSS))
	var cols := UI.hbox(12)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(cols)
	_list = UI.vbox(4)
	var sc := UI.scroll(_list, 200)
	sc.custom_minimum_size.x = 210 if w > 600.0 else 150
	cols.add_child(sc)
	var right := UI.vbox(8)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	_title = UI.label("", 22)
	right.add_child(_title)
	_diagram = Diagram.new()
	_diagram.custom_minimum_size = Vector2(0, 150)
	right.add_child(_diagram)
	_text = UI.rich("", 16)
	_text.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_text.scroll_active = true
	right.add_child(_text)
	for e in DB.lexicon:
		_list.add_child(UI.button(tr(e.title), _show.bind(e.id), 15))
	if not DB.lexicon.is_empty():
		_show(DB.lexicon[0].id)


func _show(id: String) -> void:
	_current = id
	for e in DB.lexicon:
		if e.id == id:
			_title.text = tr(e.title)
			_text.text = tr(e.text)
			_diagram.kind = str(e.get("diagram", ""))
			_diagram.visible = _diagram.kind != ""
			_diagram.queue_redraw()
	Sfx.play("click")


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()


## Small explanatory drawings: a wing profile with arrows, the S/A balance, a stalled wing.
class Diagram extends Control:
	var kind := ""

	func _arrow(a: Vector2, b: Vector2, col: Color, w := 3.0) -> void:
		draw_line(a, b, col, w)
		var d := (b - a).normalized()
		draw_colored_polygon(PackedVector2Array([b, b - d * 12.0 + d.orthogonal() * 6.0, b - d * 12.0 - d.orthogonal() * 6.0]), col)

	func _wing(c: Vector2, ang: float, sc: float) -> void:
		var pts := PackedVector2Array()
		for i in 21:
			var x := float(i) / 20.0
			var y := 0.12 * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1015 * x * x * x * x) * 5.0
			pts.append(Vector2(x - 0.5, -y - 0.03 * sin(x * PI)))
		for i in range(20, -1, -1):
			var x := float(i) / 20.0
			var y := 0.12 * (0.2969 * sqrt(x) - 0.126 * x - 0.3516 * x * x + 0.2843 * x * x * x - 0.1015 * x * x * x * x) * 2.0
			pts.append(Vector2(x - 0.5, y - 0.03 * sin(x * PI)))
		var out := PackedVector2Array()
		for p in pts:
			out.append(c + p.rotated(ang) * sc)
		draw_colored_polygon(out, Pal.WOOD)
		draw_polyline(out, Pal.INK, 2.0)

	func _draw() -> void:
		var s := size
		var c := s * 0.5
		var font := ThemeDB.fallback_font
		draw_rect(Rect2(Vector2.ZERO, s), Color("e8f4f8"))
		match kind:
			"lift", "drag":
				for i in 5:
					var y := c.y - 50.0 + i * 25.0
					draw_line(Vector2(20, y), Vector2(c.x - 140, y + 6.0), Color(Pal.GOOD, 0.5), 2.0)
				_wing(c, -0.08, 240.0)
				if kind == "lift":
					_arrow(c, c + Vector2(0, -62), Pal.MOSS_DARK, 4.0)
					draw_string(font, c + Vector2(10, -48), TranslationServer.translate("Auftrieb"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.MOSS_DARK)
					_arrow(c, c + Vector2(0, 55), Pal.CORAL_DARK, 4.0)
					draw_string(font, c + Vector2(10, 52), TranslationServer.translate("Gewicht"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.CORAL_DARK)
				else:
					_arrow(c + Vector2(60, 0), c + Vector2(150, 0), Pal.CORAL_DARK, 4.0)
					draw_string(font, c + Vector2(80, -10), TranslationServer.translate("Widerstand"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.CORAL_DARK)
					_arrow(c + Vector2(-60, 0), c + Vector2(-150, 0), Pal.MOSS_DARK, 4.0)
					draw_string(font, c + Vector2(-160, -10), TranslationServer.translate("Schub"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.MOSS_DARK)
			"com":
				var y := c.y + 10.0
				draw_line(Vector2(c.x - 200, y), Vector2(c.x + 200, y), Pal.SLATE, 10.0)
				draw_line(Vector2(c.x - 40, y - 4), Vector2(c.x + 60, y - 4), Pal.WOOD, 14.0)
				var sx := c.x - 30.0
				var ax := c.x + 20.0
				_arrow(Vector2(sx, y), Vector2(sx, y + 52), Pal.CORAL_DARK, 4.0)
				draw_circle(Vector2(sx, y), 10, Pal.CORAL)
				draw_string(font, Vector2(sx - 6, y + 5), "S", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Pal.CREAM)
				_arrow(Vector2(ax, y), Vector2(ax, y - 52), Pal.MOSS_DARK, 4.0)
				draw_circle(Vector2(ax, y), 10, Pal.GOOD)
				draw_string(font, Vector2(ax - 6, y + 5), "A", HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Pal.CREAM)
				draw_string(font, Vector2(c.x - 200, 24), TranslationServer.translate("← vorn"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.INK)
				draw_string(font, Vector2(c.x + 130, 24), TranslationServer.translate("hinten →"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.INK)
				draw_string(font, Vector2(c.x - 150, s.y - 10), TranslationServer.translate("S etwas vor A = stabil"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.MOSS_DARK)
			"stall":
				_wing(c, -0.38, 240.0)
				for i in 4:
					var y := c.y - 30.0 + i * 22.0
					draw_line(Vector2(20, y + 30), Vector2(c.x - 120, y + 50.0), Color(Pal.GOOD, 0.5), 2.0)
				for i in 5:
					var p := c + Vector2(-20 + i * 30, -40 - (i % 2) * 10)
					draw_arc(p, 10, 0, PI * 1.5, 10, Pal.CORAL_DARK, 2.0)
				draw_string(font, c + Vector2(-60, -70), TranslationServer.translate("Strömung reißt ab"), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.CORAL_DARK)
