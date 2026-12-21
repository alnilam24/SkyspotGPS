extends Control
## 2D side of the hangar editor: part catalogue (left), live statistics (right), toolbar (top),
## selection tools (bottom), blueprints & share codes, keyboard shortcuts.

signal done()
signal test_flight()
signal open_research()
signal open_lexicon()

const CATS := [
	["cockpit", "Cockpits"], ["fuselage", "Rumpf"], ["tank", "Tanks"], ["wing", "Flügel"],   # i18n
	["tail", "Leitwerk"], ["engine", "Motoren"], ["gear", "Fahrwerk"], ["util", "Extras"],   # i18n
]
const STEPS := [0.05, 0.1, 0.25, 0.5]

var model: EditorModel
var hangar: Node3D
var baker: SubViewport

var _cat := "cockpit"
var _cat_buttons := {}
var _list: VBoxContainer
var _icons := {}                     # id -> Array[TextureRect]
var _stats: RichTextLabel
var _money: Label
var _hover: Label
var _hint: Label
var _sel_panel: PanelContainer
var _sel_title: Label
var _sliders := {}
var _shape_box: VBoxContainer
var _btn_undo: Button
var _btn_redo: Button
var _btn_mirror: Button
var _btn_drag: Button
var _btn_paint: Button
var _btn_step: Button
var _btn_paste: Button
var _swatches: HBoxContainer
var _modal: Control
var _silent := false


func setup(m: EditorModel, h: Node3D) -> void:
	model = m
	hangar = h
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	baker = preload("res://scripts/editor/icon_baker.gd").new()
	add_child(baker)
	baker.icon_ready.connect(_on_icon)
	_build_top()
	_build_catalog()
	_build_stats()
	_build_selection()
	_hover = UI.label("", 16)
	_hover.add_theme_color_override("font_outline_color", Pal.CREAM)
	_hover.add_theme_constant_override("outline_size", 6)
	UI.place(_hover, Vector2(0, 1), Vector2(300, -36), Vector2(600, 26))
	add_child(_hover)
	_hint = UI.label("", 14, Pal.SLATE)
	_hint.add_theme_color_override("font_outline_color", Pal.CREAM)
	_hint.add_theme_constant_override("outline_size", 5)
	UI.place(_hint, Vector2(0, 0), Vector2(300, 64), Vector2(660, 22))
	add_child(_hint)
	hangar.hover_changed.connect(func(t): _hover.text = t)
	model.changed.connect(_refresh)
	model.refused.connect(func(r):
		Sfx.play("error")
		EventBus.toast.emit(r, "warn"))
	EventBus.money_changed.connect(func(_v): _refresh_money())
	_show_cat(_cat)
	_refresh()


# ============================================================ layout
func _build_top() -> void:
	var bar := UI.panel(Color(Pal.CREAM, 0.94))
	UI.place(bar, Vector2(0, 0), Vector2(8, 8), Vector2(0, 0))
	bar.anchor_right = 1.0
	bar.offset_right = -8
	add_child(bar)
	var h := UI.hbox(6)
	bar.add_child(h)
	h.add_child(UI.accent(UI.button(tr("Fertig"), _finish, 16), Pal.MOSS))
	_btn_undo = UI.button("↶", func(): model.undo(), 18)
	_btn_redo = UI.button("↷", func(): model.redo(), 18)
	h.add_child(_btn_undo)
	h.add_child(_btn_redo)
	_btn_mirror = UI.button("", _toggle_mirror, 15)
	h.add_child(_btn_mirror)
	h.add_child(UI.button("<", func(): model.move_mirror_plane(-model.step), 15))
	h.add_child(UI.button(">", func(): model.move_mirror_plane(model.step), 15))
	_btn_step = UI.button("", _cycle_step, 15)
	h.add_child(_btn_step)
	_btn_drag = UI.button(tr("Widerstand"), _toggle_drag, 15)
	h.add_child(_btn_drag)
	_btn_paint = UI.button(tr("Pinsel"), _toggle_paint, 15)
	h.add_child(_btn_paint)
	h.add_child(UI.button(tr("Ansicht"), func(): hangar.reset_view(), 15))
	h.add_child(UI.button(tr("Baupläne"), _blueprints, 15))
	h.add_child(UI.button(tr("Forschung"), func(): open_research.emit(), 15))
	var lex := UI.button("?", func(): open_lexicon.emit(), 15)
	lex.tooltip_text = tr("Lexikon: Auftrieb, Schwerpunkt & Co.")
	h.add_child(lex)
	h.add_child(UI.spacer())
	_money = UI.label("", 18)
	h.add_child(_money)
	h.add_child(UI.accent(UI.button(tr("Testflug"), _test_flight, 16), Pal.CORAL))
	_btn_undo.tooltip_text = tr("Rückgängig (Strg+Z)")
	_btn_redo.tooltip_text = tr("Wiederholen (Strg+Y)")
	for b in h.get_children():
		if b is Button:
			_compact(b)


static func _compact(b: Button) -> void:
	for st in ["normal", "hover", "pressed", "disabled"]:
		var sb: StyleBox = b.get_theme_stylebox(st)
		if sb is StyleBoxFlat:
			var c := (sb as StyleBoxFlat).duplicate() as StyleBoxFlat
			c.content_margin_left = 9
			c.content_margin_right = 9
			b.add_theme_stylebox_override(st, c)


func _build_catalog() -> void:
	var p := UI.panel()
	UI.place(p, Vector2(0, 0), Vector2(8, 64), Vector2(284, 0))
	p.anchor_bottom = 1.0
	p.offset_bottom = -8
	add_child(p)
	var v := UI.vbox(6)
	p.add_child(v)
	var grid := GridContainer.new()
	grid.columns = 2
	grid.add_theme_constant_override("h_separation", 4)
	grid.add_theme_constant_override("v_separation", 4)
	v.add_child(grid)
	for c in CATS:
		var b := UI.button(tr(c[1]), _show_cat.bind(c[0]), 14)
		b.toggle_mode = true
		b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		grid.add_child(b)
		_cat_buttons[c[0]] = b
	_list = UI.vbox(4)
	v.add_child(UI.scroll(_list, 200))


func _build_stats() -> void:
	var p := UI.panel()
	UI.place(p, Vector2(1, 0), Vector2(-318, 64), Vector2(310, 0))
	p.anchor_bottom = 1.0
	p.offset_bottom = -8
	add_child(p)
	_stats = UI.rich("", 15)
	p.add_child(UI.scroll(_stats, 200))


func _build_selection() -> void:
	_sel_panel = UI.panel()
	UI.place(_sel_panel, Vector2(0.5, 1), Vector2(-330, -8), Vector2(660, 0))
	_sel_panel.grow_vertical = Control.GROW_DIRECTION_BEGIN
	add_child(_sel_panel)
	var v := UI.vbox(6)
	_sel_panel.add_child(v)
	var top := UI.hbox(6)
	v.add_child(top)
	_sel_title = UI.label("", 16)
	_sel_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_sel_title.clip_text = true
	top.add_child(_sel_title)
	top.add_child(UI.button(tr("Kopieren"), _copy, 14))
	_btn_paste = UI.button(tr("Einfügen"), _paste, 14)
	top.add_child(_btn_paste)
	top.add_child(UI.accent(UI.button(tr("Löschen"), func(): model.delete_selection(), 14), Pal.CORAL))
	var mv := UI.hbox(4)
	v.add_child(mv)
	mv.add_child(UI.label(tr("Verschieben:"), 14, Pal.SLATE))
	for e in [["X−", Vector3(-1, 0, 0)], ["X+", Vector3(1, 0, 0)], ["Y−", Vector3(0, -1, 0)], ["Y+", Vector3(0, 1, 0)], [tr("vor"), Vector3(0, 0, -1)], [tr("zurück"), Vector3(0, 0, 1)]]:
		var dir: Vector3 = e[1]
		mv.add_child(UI.button(e[0], func(): model.move_selection(dir * model.step), 14))
	mv.add_child(UI.label(tr("Drehen:"), 14, Pal.SLATE))
	for e in [["X", Vector3.RIGHT], ["Y", Vector3.UP], ["Z", Vector3.BACK]]:
		var ax: Vector3 = e[1]
		mv.add_child(UI.button(e[0], func(): model.rotate_selection(ax), 14))
	_shape_box = UI.vbox(2)
	v.add_child(_shape_box)
	for e in [["len", "Länge", 0.5, 3.0], ["taper", "Verjüngung", 0.3, 1.5], ["round", "Rundung", 0.0, 1.0]]:   # i18n
		var row := UI.hbox(6)
		var l := UI.label(tr(e[1]), 14)
		l.custom_minimum_size.x = 110
		row.add_child(l)
		var s := HSlider.new()
		s.min_value = e[2]
		s.max_value = e[3]
		s.step = 0.05
		s.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		s.custom_minimum_size.y = 24
		var key: String = e[0]
		s.drag_ended.connect(func(changed_val: bool):
			if changed_val and not _silent:
				model.set_param(key, s.value))
		row.add_child(s)
		var val := UI.label("", 14)
		val.custom_minimum_size.x = 44
		row.add_child(val)
		s.value_changed.connect(func(x): val.text = "%.2f" % x)
		_sliders[key] = s
		_shape_box.add_child(row)
	_swatches = UI.hbox(4)
	v.add_child(_swatches)
	_swatches.add_child(UI.label(tr("Farbe:"), 14, Pal.SLATE))
	for c in Pal.PAINT:
		var col: Color = c
		var b := Button.new()
		b.custom_minimum_size = Vector2(30, 26)
		b.focus_mode = Control.FOCUS_NONE
		var sb := UI.box(col, 6, Pal.INK.lightened(0.3), 1)
		b.add_theme_stylebox_override("normal", sb)
		b.add_theme_stylebox_override("hover", UI.box(col.lightened(0.15), 6, Pal.INK, 2))
		b.add_theme_stylebox_override("pressed", UI.box(col, 6, Pal.INK, 3))
		b.pressed.connect(func(): _pick_color(col.to_html(false)))
		_swatches.add_child(b)


# ============================================================ catalogue
func _show_cat(cat: String) -> void:
	_cat = cat
	for k in _cat_buttons:
		_cat_buttons[k].button_pressed = k == cat
	UI.clear(_list)
	_icons.clear()
	var last_sub := ""
	for id in DB.part_order:
		var d: Dictionary = DB.parts[id]
		if d.cat != cat:
			continue
		if d.sub != last_sub:
			last_sub = d.sub
			_list.add_child(UI.label(tr(d.sub), 15, Pal.SLATE))
		_list.add_child(_card(id, d))


func _card(id: String, d: Dictionary) -> Control:
	var unlocked := GameState.is_unlocked(id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.custom_minimum_size = Vector2(0, 66)
	b.tooltip_text = tr(d.desc)
	var h := UI.hbox(6)
	h.mouse_filter = Control.MOUSE_FILTER_IGNORE
	h.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	h.offset_left = 4
	h.offset_right = -4
	b.add_child(h)
	var icon := TextureRect.new()
	icon.custom_minimum_size = Vector2(58, 58)
	icon.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	icon.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	icon.mouse_filter = Control.MOUSE_FILTER_IGNORE
	icon.size_flags_vertical = Control.SIZE_SHRINK_CENTER
	h.add_child(icon)
	if not _icons.has(id):
		_icons[id] = []
	_icons[id].append(icon)
	baker.request(id)
	var v := UI.vbox(0)
	v.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	v.alignment = BoxContainer.ALIGNMENT_CENTER
	h.add_child(v)
	var n := UI.label(tr(d.name), 14, Pal.INK)
	n.clip_text = true
	n.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(n)
	var info := "%s · %s" % [Economy.format_money(int(d.price)), _short(d)] if unlocked else tr("in Forschung freischalten")
	var l := UI.label(info, 12, Pal.SLATE)
	l.clip_text = true
	l.mouse_filter = Control.MOUSE_FILTER_IGNORE
	v.add_child(l)
	if unlocked:
		b.add_theme_stylebox_override("normal", UI.box(Color(Pal.CREAM), 8, Pal.SAND, 1))
		b.add_theme_stylebox_override("hover", UI.box(Color(Pal.SAND_LIGHT), 8, Pal.TURQUOISE, 2))
		b.add_theme_stylebox_override("pressed", UI.box(Color(Pal.SAND_LIGHT), 8, Pal.TURQUOISE_DARK, 2))
		b.pressed.connect(func():
			Sfx.play("click")
			hangar.set_build(EditorModel.single_group(id, _default_color(d)))
			_refresh_hint())
	else:
		b.add_theme_stylebox_override("normal", UI.box(Color("ece6da"), 8, Pal.SAND, 1))
		b.add_theme_stylebox_override("hover", UI.box(Color("ece6da"), 8, Pal.SAND, 1))
		b.modulate = Color(1, 1, 1, 0.55)
		b.pressed.connect(func():
			EventBus.toast.emit(tr("„%s“ wird in der Forschung freigeschaltet.") % tr(d.name), "info"))
	return b


static func _default_color(d: Dictionary) -> String:
	match d.cat:
		"cockpit", "tail": return "f08a6c"
		"wing": return "fff8ec"
		"fuselage", "tank": return "e9d3a6"
	return ""


func _short(d: Dictionary) -> String:
	if d.has("wing"):
		var w: Dictionary = d.wing
		return tr("%.1f m² · bis %s") % [float(w.span) * float(w.chord) * (1.0 + float(w.taper)) * 0.5, Settings.speed_text(float(d.get("max_speed", 999)))]
	if d.has("engine"):
		if int(d.engine.get("booster", 0)) > 0:
			return tr("%.1f kN Schub für %d s") % [float(d.engine.thrust) / 1000.0, int(d.engine.booster)]
		return tr("%.1f kN Schub") % (float(d.engine.thrust) / 1000.0)
	if d.has("gear"):
		return tr("trägt %d kg") % int(float(d.gear.max_load) / Aero.G)
	if d.get("fuel", 0) > 0:
		return tr("%d l Treibstoff") % int(d.fuel)
	if d.get("battery", 0) > 0:
		return tr("%d kWh Akku") % int(d.battery)
	if d.get("cargo_vol", 0) > 0:
		return tr("%d Einh. · %d kg Fracht") % [int(d.cargo_vol), int(d.cargo_kg)]
	if d.get("seats", 0) > 0:
		return tr("%d kg · %d Sitz(e)") % [int(d.mass), int(d.seats) + int(d.get("passengers", 0))]
	return tr("%d kg") % int(d.mass)


func _on_icon(id: String, tex: Texture2D) -> void:
	for icon in _icons.get(id, []):
		if is_instance_valid(icon):
			icon.texture = tex


# ============================================================ refresh
func _refresh() -> void:
	_btn_undo.disabled = not model.can_undo()
	_btn_redo.disabled = not model.can_redo()
	_btn_mirror.text = tr("Spiegel an") if model.mirror else tr("Spiegel aus")
	_btn_step.text = "%s m" % str(model.step)
	_btn_drag.button_pressed = hangar.drag_view
	_btn_drag.toggle_mode = true
	_btn_paint.toggle_mode = true
	_btn_paint.button_pressed = hangar.tool == "paint"
	_btn_paste.disabled = model.clipboard.is_empty()
	_refresh_money()
	_refresh_stats()
	_refresh_selection()
	_refresh_hint()


func _refresh_money() -> void:
	_money.text = tr("Kreativ") if GameState.is_creative() else Economy.format_money(GameState.money)


func _refresh_hint() -> void:
	var t := ""
	match hangar.tool:
		"build":
			t = tr("Bauen: Klick auf einen grünen Punkt · %s drehen · Rechtsklick/Esc abbrechen") % "Q/E/R"
		"paint":
			t = tr("Pinsel: Teile anklicken zum Färben · Esc beendet")
		_:
			t = tr("Teil anklicken zum Auswählen (Umschalt = mehrere) · Rechte Maustaste drehen, Mausrad zoomen")
	if Settings.use_touch():
		t = tr("Tippen = setzen/auswählen · Wischen = drehen · zwei Finger = zoomen")
	_hint.text = t


func _refresh_selection() -> void:
	var sel := model.selection
	_sel_panel.visible = not sel.is_empty() or hangar.tool == "paint" or not model.clipboard.is_empty()
	if sel.is_empty():
		_sel_title.text = tr("Pinselfarbe wählen") if hangar.tool == "paint" else tr("Nichts ausgewählt")
		_shape_box.visible = false
		return
	var first := model.design.find(sel[0])
	var d := DB.part(first.id)
	_sel_title.text = tr(d.name) if sel.size() == 1 else tr("%d Teile ausgewählt") % sel.size()
	var seg := PartGeo.is_segment(d)
	_shape_box.visible = seg
	if seg:
		var pr := PartGeo.params(first)
		_silent = true
		for k in _sliders:
			_sliders[k].value = float(pr[k])
		_silent = false


func _refresh_stats() -> void:
	var hold: Array = GameState.cargo_hold if not GameState.is_creative() else []
	var s := model.stats()
	if model.design.count() >= 4:
		for w in s.warnings:
			if str(w).begins_with("Schwerpunkt hinter"):
				Tutorial.tip("tail_heavy")
			elif str(w).begins_with("Zu schwer"):
				Tutorial.tip("too_heavy")
			elif str(w).begins_with("Kein Leitwerk") and model.design.count() >= 6:
				Tutorial.tip("no_tail")
	var t := "[b]%s[/b]\n" % tr("Werte")
	t += _row(tr("Teile"), "%d / %d" % [s.parts, AircraftDesign.MAX_PARTS])
	t += _row(tr("Masse leer"), "%d kg" % roundi(s.mass_empty))
	t += _row(tr("Masse vollgetankt"), "%d kg" % roundi(s.mass_full))
	if not hold.is_empty():
		var sc := AircraftStats.compute(model.design, {"cargo": CargoLogic.mass_points(model.design, hold)})
		t += _row(tr("mit Fracht"), "%d kg" % roundi(sc.mass))
	t += "\n[b]%s[/b]\n" % tr("Aerodynamik")
	t += _row(tr("Auftriebsfläche"), "%.1f m²" % s.lift_area)
	t += _row(tr("Widerstandsfläche"), "%.2f m²" % s.cda)
	t += _row(tr("Gleitzahl (A/W)"), "%.1f" % s.ld if s.ld > 0 else "–")
	t += "\n[b]%s[/b]\n" % tr("Antrieb")
	t += _row(tr("Schub"), "%.1f kN" % (s.thrust / 1000.0))
	t += _row(tr("Schub/Gewicht"), "%.2f" % s.twr)
	t += "\n[b]%s[/b]\n" % tr("Geschwindigkeit")
	t += _row(tr("Abheben"), Settings.speed_text(s.v_takeoff) if s.v_takeoff > 0 else "–")
	t += _row(tr("Reise"), Settings.speed_text(s.v_cruise) if s.v_cruise > 0 else "–")
	t += _row(tr("Höchst"), Settings.speed_text(s.v_max) if s.v_max > 0 else "–")
	if s.max_speed_struct < 900:
		t += _row(tr("Strukturgrenze"), "%s\n[color=#5d7480][font_size=13]%s[/font_size][/color]" % [Settings.speed_text(s.max_speed_struct), tr(s.weakest)])
	t += "\n[b]%s[/b]\n" % tr("Reichweite")
	t += _row(tr("Treibstoff"), "%d l" % roundi(s.fuel) + (" + %d kWh" % roundi(s.battery) if s.battery > 0 else ""))
	t += _row(tr("Verbrauch"), "%.1f l/min" % (s.flow_cruise * 60.0))
	t += _row(tr("Reichweite"), "%.1f km" % s.range_km)
	t += _row(tr("Flugzeit"), UI.time_text(s.endurance) if s.endurance > 0 else "–")
	t += "\n[b]%s[/b]\n" % tr("Fracht")
	t += _row(tr("Frachtraum"), tr("%d Einh. · %d kg") % [roundi(s.cargo_vol), roundi(s.cargo_kg)])
	t += _row(tr("Sitze"), "%d" % (s.seats + s.passengers))
	t += "\n" + _row("[b]%s[/b]" % tr("Baukosten"), "[b]%s[/b]" % Economy.format_money(s.price))
	t += "\n[color=#e0a400]●[/color] %s   [color=#3aa0d8]●[/color] %s\n" % [tr("Schwerpunkt (S)"), tr("Auftrieb (A)")]
	var warns: Array = s.warnings
	if warns.is_empty():
		t += "\n[color=#3aa0d8]✓ %s[/color]" % tr("Flugbereit")
	else:
		t += "\n[b]%s[/b]\n" % tr("Hinweise")
		for w in warns:
			t += "[color=#c0392b]⚠ %s[/color]\n" % tr(w)
	_stats.text = t


static func _row(k: String, v: String) -> String:
	return "%s  [color=#2f4550][b]%s[/b][/color]\n" % [k, v]


# ============================================================ actions
func _toggle_mirror() -> void:
	model.mirror = not model.mirror
	model.changed.emit()


func _cycle_step() -> void:
	var i := STEPS.find(model.step)
	model.step = STEPS[(i + 1) % STEPS.size()]
	_refresh()


func _toggle_drag() -> void:
	hangar.drag_view = not hangar.drag_view
	hangar.refresh()
	_refresh()


func _toggle_paint() -> void:
	hangar.set_tool("select" if hangar.tool == "paint" else "paint")
	_refresh()


func _pick_color(c: String) -> void:
	hangar.paint_color = c
	if not model.selection.is_empty() and hangar.tool != "paint":
		model.paint(model.selection, c)
	else:
		EventBus.toast.emit(tr("Pinselfarbe gewählt – Teile anklicken"), "info")
		if hangar.tool != "paint":
			hangar.set_tool("paint")
			_refresh()


func _copy() -> void:
	var n := model.copy_selection()
	if n > 0:
		EventBus.toast.emit(tr("%d Teile kopiert") % n, "info")
	_refresh()


func _paste() -> void:
	if model.clipboard.is_empty():
		return
	hangar.set_build(model.clipboard.duplicate(true))
	_refresh()


func _finish() -> void:
	var s := model.stats()
	if model.design.cockpit().is_empty():
		EventBus.toast.emit(tr("Ohne Cockpit kann niemand fliegen – baue eins ein."), "warn")
		return
	if s.warnings.has("Nicht alle Teile sind verbunden"):
		EventBus.toast.emit(tr("Einige Teile hängen in der Luft – verbinde oder lösche sie."), "warn")
		return
	done.emit()


func _test_flight() -> void:
	if model.design.cockpit().is_empty():
		EventBus.toast.emit(tr("Für einen Testflug brauchst du ein Cockpit."), "warn")
		return
	test_flight.emit()


# ============================================================ keyboard
func _unhandled_input(event: InputEvent) -> void:
	if not visible or _modal != null:
		return
	if not (event is InputEventKey) or not event.pressed or event.echo and not _is_move_key(event):
		return
	var k := event as InputEventKey
	var ctrl := k.ctrl_pressed or k.meta_pressed
	if ctrl and k.physical_keycode == KEY_Z:
		model.undo()
	elif ctrl and k.physical_keycode == KEY_Y:
		model.redo()
	elif ctrl and k.physical_keycode == KEY_C:
		_copy()
	elif ctrl and k.physical_keycode == KEY_V:
		_paste()
	elif ctrl and k.physical_keycode == KEY_A:
		model.select_all()
	elif event.is_action_pressed("ed_rot_x"):
		_rotate(Vector3.UP)
	elif event.is_action_pressed("ed_rot_y"):
		_rotate(Vector3.BACK)
	elif event.is_action_pressed("ed_rot_z"):
		_rotate(Vector3.RIGHT)
	elif event.is_action_pressed("ed_mirror"):
		_toggle_mirror()
	elif event.is_action_pressed("ed_delete") or k.physical_keycode == KEY_BACKSPACE:
		model.delete_selection()
	elif event.is_action_pressed("ed_view_reset"):
		hangar.reset_view()
	elif event.is_action_pressed("ed_drag_view"):
		_toggle_drag()
	elif event.is_action_pressed("ed_paint"):
		_toggle_paint()
	elif k.physical_keycode == KEY_ESCAPE:
		if hangar.tool != "select":
			hangar.set_tool("select")
		else:
			model.select(-1)
		_refresh()
	elif _is_move_key(event):
		var d := Vector3.ZERO
		match k.physical_keycode:
			KEY_LEFT: d = Vector3(-1, 0, 0)
			KEY_RIGHT: d = Vector3(1, 0, 0)
			KEY_UP: d = Vector3(0, 0, -1)
			KEY_DOWN: d = Vector3(0, 0, 1)
			KEY_PAGEUP: d = Vector3(0, 1, 0)
			KEY_PAGEDOWN: d = Vector3(0, -1, 0)
		model.move_selection(d * model.step)
	else:
		return
	get_viewport().set_input_as_handled()


static func _is_move_key(event: InputEvent) -> bool:
	return event is InputEventKey and (event as InputEventKey).physical_keycode in [KEY_LEFT, KEY_RIGHT, KEY_UP, KEY_DOWN, KEY_PAGEUP, KEY_PAGEDOWN]


func _rotate(axis: Vector3) -> void:
	if hangar.tool == "build":
		hangar.rotate_ghost(axis)
	else:
		model.rotate_selection(axis)


# ============================================================ blueprints
func _close_modal() -> void:
	if _modal:
		_modal.queue_free()
		_modal = null


func _blueprints() -> void:
	_close_modal()
	var r := UI.modal(self, 720, tr("Baupläne"))
	_modal = r[0]
	var v: VBoxContainer = r[1]
	var save_row := UI.hbox(6)
	var name_edit := LineEdit.new()
	name_edit.text = model.design.name
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	name_edit.placeholder_text = tr("Name des Bauplans")
	save_row.add_child(name_edit)
	save_row.add_child(UI.accent(UI.button(tr("Aktuelles Flugzeug speichern"), func(): _save_blueprint(name_edit.text), 15), Pal.MOSS))
	v.add_child(save_row)
	var list := UI.vbox(6)
	v.add_child(UI.scroll(list, 300))
	if GameState.blueprints.is_empty():
		list.add_child(UI.label(tr("Noch keine Baupläne gespeichert."), 15, Pal.SLATE))
	for i in GameState.blueprints.size():
		list.add_child(_bp_row(i))
	var code_row := UI.hbox(6)
	code_row.add_child(UI.button(tr("Als Code teilen"), _export_code, 15))
	code_row.add_child(UI.button(tr("Code einfügen"), _import_code, 15))
	code_row.add_child(UI.button(tr("Vorlage: Tillys Spatz"), func():
		_close_modal()
		model.load_design(AircraftDesign.from_dict(DB.presets.starter.design)), 15))
	code_row.add_child(UI.spacer())
	code_row.add_child(UI.button(tr("Schließen"), _close_modal, 15))
	v.add_child(code_row)


func _bp_row(i: int) -> Control:
	var bp: Dictionary = GameState.blueprints[i]
	var h := UI.hbox(8)
	var tr_ := TextureRect.new()
	tr_.custom_minimum_size = Vector2(128, 72)
	tr_.expand_mode = TextureRect.EXPAND_IGNORE_SIZE
	tr_.stretch_mode = TextureRect.STRETCH_KEEP_ASPECT_CENTERED
	var thumb: String = bp.get("thumb", "")
	if thumb != "":
		var img := Image.new()
		if img.load_png_from_buffer(Marshalls.base64_to_raw(thumb)) == OK:
			tr_.texture = ImageTexture.create_from_image(img)
	h.add_child(tr_)
	var d := AircraftDesign.from_dict(bp.design)
	var info := UI.vbox(2)
	info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ne := LineEdit.new()
	ne.text = bp.name
	ne.text_submitted.connect(func(t):
		bp.name = t
		EventBus.toast.emit(tr("Umbenannt"), "info"))
	ne.focus_exited.connect(func(): bp.name = ne.text)
	info.add_child(ne)
	info.add_child(UI.label(tr("%d Teile · %s") % [d.count(), Economy.format_money(d.total_price())], 14, Pal.SLATE))
	h.add_child(info)
	h.add_child(UI.accent(UI.button(tr("Laden"), func():
		_close_modal()
		if model.load_design(AircraftDesign.from_dict(bp.design)):
			EventBus.toast.emit(tr("Bauplan „%s“ geladen") % bp.name, "good")
			hangar.reset_view(), 14), Pal.TURQUOISE))
	h.add_child(UI.button(tr("Löschen"), func():
		GameState.blueprints.erase(bp)
		_blueprints(), 14))
	return h


func _save_blueprint(name: String) -> void:
	if model.design.count() == 0:
		return
	name = name.strip_edges()
	if name == "":
		name = tr("Bauplan %d") % (GameState.blueprints.size() + 1)
	model.design.name = name
	var entry := {"name": name, "design": model.design.to_dict(), "thumb": _thumbnail()}
	for i in GameState.blueprints.size():
		if GameState.blueprints[i].name == name:
			GameState.blueprints[i] = entry
			EventBus.toast.emit(tr("Bauplan „%s“ überschrieben") % name, "good")
			_blueprints()
			return
	GameState.blueprints.append(entry)
	EventBus.toast.emit(tr("Bauplan „%s“ gespeichert") % name, "good")
	_blueprints()


func _thumbnail() -> String:
	var img := get_viewport().get_texture().get_image()
	if img == null or img.is_empty():
		return ""
	# crop the 3D area between the side panels
	var w := img.get_width()
	var h := img.get_height()
	var x0 := int(w * 0.24)
	var cw := int(w * 0.52)
	var ch := int(cw * 9.0 / 16.0)
	var y0 := clampi(int(h * 0.5 - ch * 0.5), 0, h - ch)
	var crop := img.get_region(Rect2i(x0, y0, cw, ch))
	crop.resize(192, 108, Image.INTERPOLATE_BILINEAR)
	return Marshalls.raw_to_base64(crop.save_png_to_buffer())


func _export_code() -> void:
	var code := model.design.to_code()
	DisplayServer.clipboard_set(code)
	_close_modal()
	var r := UI.modal(self, 640, tr("Bauplan-Code"))
	_modal = r[0]
	var v: VBoxContainer = r[1]
	v.add_child(UI.label(tr("Der Code ist in der Zwischenablage. Andere können ihn über „Code einfügen“ laden."), 15, Pal.SLATE, true))
	var te := TextEdit.new()
	te.text = code
	te.custom_minimum_size = Vector2(0, 160)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.editable = false
	v.add_child(te)
	v.add_child(UI.button(tr("Schließen"), _close_modal, 15))


func _import_code() -> void:
	_close_modal()
	var r := UI.modal(self, 640, tr("Code einfügen"))
	_modal = r[0]
	var v: VBoxContainer = r[1]
	var te := TextEdit.new()
	te.custom_minimum_size = Vector2(0, 160)
	te.wrap_mode = TextEdit.LINE_WRAPPING_BOUNDARY
	te.placeholder_text = "WW1:…"
	v.add_child(te)
	var h := UI.hbox(6)
	h.add_child(UI.accent(UI.button(tr("Laden"), func():
		var d := AircraftDesign.from_code(te.text.strip_edges())
		if d == null or d.count() == 0:
			Sfx.play("error")
			EventBus.toast.emit(tr("Dieser Code ist ungültig."), "bad")
			return
		var locked := d.parts.filter(func(p): return not GameState.is_unlocked(p.id))
		if not locked.is_empty():
			EventBus.toast.emit(tr("Der Bauplan enthält %d noch nicht erforschte Teile.") % locked.size(), "warn")
			return
		_close_modal()
		if model.load_design(d):
			EventBus.toast.emit(tr("Bauplan geladen"), "good")
			hangar.reset_view(), 15), Pal.MOSS))
	h.add_child(UI.button(tr("Abbrechen"), _close_modal, 15))
	v.add_child(h)
