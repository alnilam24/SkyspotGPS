extends Control
## Settings screen: graphics, sound, controls (incl. key remapping), language and units.
## Every change is saved at once (Settings.save_settings emits settings_changed).

signal closed

var _wait_action := ""
var _key_buttons := {}
var _body: VBoxContainer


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
	var w := minf(720.0, s.x - 24.0)
	var h := minf(640.0, s.y - 24.0)
	panel.position = (s - Vector2(w, h)) * 0.5
	panel.size = Vector2(w, h)
	var v := UI.vbox(8)
	panel.add_child(v)
	var top := UI.hbox(8)
	v.add_child(top)
	var t := UI.title(tr("Einstellungen"))
	t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	top.add_child(t)
	top.add_child(UI.accent(UI.button(tr("Fertig"), _close, 16), Pal.MOSS))
	_body = UI.vbox(6)
	var sc := UI.scroll(_body, 300)
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(sc)
	_build()


func _build() -> void:
	UI.clear(_body)
	_key_buttons.clear()
	_section(tr("Allgemein"))
	_option(tr("Sprache"), ["Deutsch", "English"], ["de", "en"], Settings.language, func(x):
		Settings.language = x
		Settings.apply_language()
		_save()
		_build())
	_option(tr("Geschwindigkeit in"), [tr("km/h"), tr("Knoten")], ["kmh", "kn"], Settings.units, func(x):
		Settings.units = x
		_save())
	_slider(tr("Tageslänge"), 0.25, 4.0, 0.25, Settings.day_speed, func(x): return tr("%s× (1 Tag = %d min)") % [str(snappedf(x, 0.01)), roundi(24.0 / x)], func(x):
		Settings.day_speed = x
		_save())
	_check(tr("Tipps anzeigen"), Settings.show_tips, func(x):
		Settings.show_tips = x
		_save())

	_section(tr("Grafik"))
	_option(tr("Qualität"), [tr("Niedrig"), tr("Mittel"), tr("Hoch")], ["low", "mid", "high"], Settings.quality, func(x):
		Settings.quality = x
		_save())
	_note(tr("Die Qualität (Schatten, Bäume, Gelände-Detail) wirkt nach dem Neuladen der Seite."))
	_slider(tr("Sichtweite"), 2500.0, 9000.0, 250.0, Settings.view_distance, func(x): return "%.1f km" % (x / 1000.0), func(x):
		Settings.view_distance = x
		_save())

	_section(tr("Ton"))
	_slider(tr("Gesamtlautstärke"), 0.0, 1.0, 0.05, Settings.vol_master, func(x): return "%d %%" % roundi(x * 100.0), func(x):
		Settings.vol_master = x
		_save())
	_slider(tr("Motor"), 0.0, 1.0, 0.05, Settings.vol_engine, func(x): return "%d %%" % roundi(x * 100.0), func(x):
		Settings.vol_engine = x
		_save())
	_slider(tr("Effekte"), 0.0, 1.0, 0.05, Settings.vol_fx, func(x): return "%d %%" % roundi(x * 100.0), func(x):
		Settings.vol_fx = x
		_save()
		Sfx.play("click"))

	_section(tr("Steuerung"))
	_slider(tr("Maus-Empfindlichkeit"), 0.3, 2.5, 0.1, Settings.mouse_sens, func(x): return "%.1f" % x, func(x):
		Settings.mouse_sens = x
		_save())
	_check(tr("Höhenruder umkehren (Pfeil hoch = Nase hoch)"), Settings.invert_pitch, func(x):
		Settings.invert_pitch = x
		_save())
	_option(tr("Touch-Steuerung"), [tr("Automatisch"), tr("An"), tr("Aus")], ["auto", "on", "off"], Settings.touch_controls, func(x):
		Settings.touch_controls = x
		_save())
	_section(tr("Tastenbelegung"))
	_note(tr("„Ändern“ drücken, dann die neue Taste. Esc bricht ab."))
	for action in Settings.ACTIONS:
		var h := UI.hbox(8)
		var l := UI.label(tr(Settings.ACTIONS[action][0]), 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(l)
		var b := UI.button(Settings.key_names(action), _start_rebind.bind(action), 14)
		b.custom_minimum_size.x = 150
		h.add_child(b)
		_key_buttons[action] = b
		_body.add_child(h)
	_body.add_child(UI.button(tr("Alle Tasten zurücksetzen"), func():
		Settings.reset_bindings()
		_build(), 15))


func _save() -> void:
	Settings.save_settings()


func _section(text: String) -> void:
	var l := UI.label(text, 19, Pal.TURQUOISE_DARK)
	_body.add_child(l)


func _note(text: String) -> void:
	_body.add_child(UI.label(text, 13, Pal.SLATE, true))


func _row(text: String) -> HBoxContainer:
	var h := UI.hbox(8)
	var l := UI.label(text, 15)
	l.custom_minimum_size.x = 200
	h.add_child(l)
	_body.add_child(h)
	return h


func _option(text: String, names: Array, values: Array, current: String, cb: Callable) -> void:
	var h := _row(text)
	var o := OptionButton.new()
	for i in names.size():
		o.add_item(str(names[i]), i)
	o.selected = maxi(values.find(current), 0)
	o.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	o.item_selected.connect(func(i): cb.call(values[i]))
	h.add_child(o)


func _slider(text: String, lo: float, hi: float, step: float, value: float, fmt: Callable, cb: Callable) -> void:
	var h := _row(text)
	var sl := HSlider.new()
	sl.min_value = lo
	sl.max_value = hi
	sl.step = step
	sl.value = value
	sl.custom_minimum_size = Vector2(160, 30)
	sl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(sl)
	var vl := UI.label(fmt.call(value), 14, Pal.SLATE)
	vl.custom_minimum_size.x = 140
	h.add_child(vl)
	sl.value_changed.connect(func(x):
		vl.text = fmt.call(x)
		cb.call(x))


func _check(text: String, value: bool, cb: Callable) -> void:
	var c := CheckBox.new()
	c.text = text
	c.button_pressed = value
	c.toggled.connect(cb)
	_body.add_child(c)


func _start_rebind(action: String) -> void:
	_wait_action = action
	(_key_buttons[action] as Button).text = tr("Taste drücken …")


func _input(event: InputEvent) -> void:
	if _wait_action == "" or not (event is InputEventKey) or not event.pressed or event.echo:
		return
	get_viewport().set_input_as_handled()
	var k: int = event.physical_keycode if event.physical_keycode != 0 else event.keycode
	if k == KEY_ESCAPE:
		(_key_buttons[_wait_action] as Button).text = Settings.key_names(_wait_action)
	else:
		Settings.rebind(_wait_action, k)
		(_key_buttons[_wait_action] as Button).text = Settings.key_names(_wait_action)
	_wait_action = ""


func _unhandled_input(event: InputEvent) -> void:
	if _wait_action == "" and event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		_close()


func _close() -> void:
	closed.emit()
