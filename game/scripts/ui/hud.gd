extends Control
## In-flight HUD. All information is shown as text as well (accessible, colour-blind friendly).

var _speed: Label
var _alt: Label
var _vs: Label
var _thr_bar: ProgressBar
var _thr_label: Label
var _fuel_bar: ProgressBar
var _fuel_label: Label
var _status: Label
var _stress_bar: ProgressBar
var _stress_label: Label
var _warn: Label
var _compass: Control
var _target_label: Label
var _arrow: Control
var _mission: Label
var _gmeter: Label
var _prompt: Label
var _toasts: VBoxContainer
var _blink := 0.0
var heading := 0.0
var target_bearing := INF
var stall := false


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	# --- left instrument block
	var left := UI.panel(Color(Pal.CREAM, 0.82))
	left.position = Vector2(14, 14)
	left.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(left)
	var lv := UI.vbox(2)
	left.add_child(lv)
	_speed = UI.label("0 km/h", 30)
	_alt = UI.label("0 m", 20)
	_vs = UI.label("↕ 0.0 m/s", 16, Pal.SLATE)
	lv.add_child(_speed)
	lv.add_child(_alt)
	lv.add_child(_vs)
	_thr_label = UI.label(tr("Gas 0 %"), 15)
	lv.add_child(_thr_label)
	_thr_bar = _bar(Pal.CORAL)
	lv.add_child(_thr_bar)
	_fuel_label = UI.label(tr("Treibstoff"), 15)
	lv.add_child(_fuel_label)
	_fuel_bar = _bar(Pal.MOSS)
	lv.add_child(_fuel_bar)
	_stress_label = UI.label(tr("Belastung"), 15)
	lv.add_child(_stress_label)
	_stress_bar = _bar(Pal.GOOD)
	lv.add_child(_stress_bar)
	_status = UI.label("", 14, Pal.SLATE)
	lv.add_child(_status)
	_gmeter = UI.label("", 15)
	lv.add_child(_gmeter)
	# --- compass + target at the top
	_compass = Control.new()
	_compass.custom_minimum_size = Vector2(420, 44)
	UI.place(_compass, Vector2(0.5, 0), Vector2(-210, 10), Vector2(420, 44))
	_compass.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_compass.draw.connect(_draw_compass)
	add_child(_compass)
	_target_label = UI.label("", 16)
	UI.place(_target_label, Vector2(0.5, 0), Vector2(-210, 58), Vector2(420, 24))
	_target_label.custom_minimum_size.x = 420
	_target_label.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_target_label.add_theme_color_override("font_outline_color", Pal.CREAM)
	_target_label.add_theme_constant_override("outline_size", 5)
	add_child(_target_label)
	_arrow = Control.new()
	_arrow.custom_minimum_size = Vector2(60, 60)
	UI.place(_arrow, Vector2(0.5, 0), Vector2(-30, 84), Vector2(60, 60))
	_arrow.mouse_filter = Control.MOUSE_FILTER_IGNORE
	_arrow.draw.connect(_draw_arrow)
	add_child(_arrow)
	# --- mission info top right
	_mission = UI.label("", 16)
	UI.place(_mission, Vector2(1, 0), Vector2(-370, 14), Vector2(350, 24))
	_mission.custom_minimum_size.x = 350
	_mission.horizontal_alignment = HORIZONTAL_ALIGNMENT_RIGHT
	_mission.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	_mission.add_theme_color_override("font_outline_color", Pal.CREAM)
	_mission.add_theme_constant_override("outline_size", 6)
	add_child(_mission)
	# --- big warning
	_warn = UI.label("", 30, Pal.BAD)
	UI.place(_warn, Vector2(0.5, 0.5), Vector2(-300, -170), Vector2(600, 40))
	_warn.custom_minimum_size.x = 600
	_warn.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_warn.add_theme_color_override("font_outline_color", Pal.CREAM)
	_warn.add_theme_constant_override("outline_size", 8)
	add_child(_warn)
	# --- prompt bottom centre
	_prompt = UI.label("", 20)
	UI.place(_prompt, Vector2(0.5, 1), Vector2(-350, -150), Vector2(700, 30))
	_prompt.custom_minimum_size.x = 700
	_prompt.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	_prompt.add_theme_color_override("font_outline_color", Pal.CREAM)
	_prompt.add_theme_constant_override("outline_size", 7)
	add_child(_prompt)
	# --- toasts
	_toasts = UI.vbox(6)
	UI.place(_toasts, Vector2(0.5, 1), Vector2(-260, -170), Vector2(520, 0))
	_toasts.grow_vertical = Control.GROW_DIRECTION_BEGIN
	_toasts.custom_minimum_size.x = 520
	_toasts.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(_toasts)
	EventBus.toast.connect(toast)


func _bar(col: Color) -> ProgressBar:
	var b := ProgressBar.new()
	b.custom_minimum_size = Vector2(190, 12)
	b.show_percentage = false
	b.max_value = 1.0
	b.add_theme_stylebox_override("background", UI.box(Color(Pal.SAND, 0.8), 6))
	b.add_theme_stylebox_override("fill", UI.box(col, 6))
	return b


func _set_bar_color(b: ProgressBar, col: Color) -> void:
	b.add_theme_stylebox_override("fill", UI.box(col, 6))


func update_from(a: Aircraft, info: Dictionary) -> void:
	_speed.text = Settings.speed_text(a.airspeed)
	_alt.text = tr("Höhe %d m  (Boden %d m)") % [roundi(a.altitude), roundi(maxf(a.agl, 0.0))]
	var arrow := "↑" if a.vertical_speed > 0.3 else ("↓" if a.vertical_speed < -0.3 else "→")
	_vs.text = tr("%s Steigen %.1f m/s") % [arrow, a.vertical_speed]
	_thr_bar.value = a.throttle
	_thr_label.text = (tr("Umkehrschub") if a.reverse else tr("Gas %d %%") % roundi(a.throttle * 100.0))
	var cap: float = info.get("fuel_cap", 1.0)
	var bcap: float = info.get("battery_cap", 0.0)
	if bcap > 0.0 and cap <= 0.0:
		_fuel_bar.value = GameState.battery / maxf(bcap, 0.01)
		_fuel_label.text = tr("Akku %.0f kWh · ca. %.1f km") % [GameState.battery, info.get("range_km", 0.0)]
	else:
		_fuel_bar.value = GameState.fuel / maxf(cap, 0.01)
		_fuel_label.text = tr("Treibstoff %.0f l · ca. %.1f km") % [GameState.fuel, info.get("range_km", 0.0)]
		if a.test_flight:
			_fuel_label.text = tr("Testflug: Tank unbegrenzt")
	_set_bar_color(_fuel_bar, Pal.MOSS if _fuel_bar.value > 0.2 else Pal.WARN)
	_stress_bar.value = clampf(a.stress, 0.0, 1.0)
	_stress_label.text = tr("Belastung %d %%") % roundi(a.stress * 100.0) + ("  (" + tr(a.stress_part) + ")" if a.stress > 0.75 else "")
	_set_bar_color(_stress_bar, Pal.GOOD if a.stress < 0.75 else (Pal.WARN if a.stress < Aircraft.STRESS_WARN else Pal.BAD))
	var st: Array = []
	if a.has_util("flaps"):
		st.append(tr("Klappen AUS") if a.flaps else tr("Klappen ein"))
	st.append(tr("Fahrwerk unten") if a.gear_down else tr("Fahrwerk eingefahren"))
	if a.brake:
		st.append(tr("Bremse") if a.has_brakes else tr("keine Radbremsen"))
	if a.chute_deployed:
		st.append(tr("Bremsschirm"))
	if a.autopilot:
		st.append(tr("Autopilot"))
	if a.lights_on:
		st.append(tr("Licht"))
	_status.text = " · ".join(st)
	_gmeter.text = ""
	if info.get("fragile_limit", 0.0) > 0.0:
		var lim: float = info.fragile_limit
		_gmeter.text = tr("G-Last %.1f / max %.1f") % [absf(a.g_load), lim]
		_gmeter.add_theme_color_override("font_color", Pal.BAD if absf(a.g_load) > lim * 0.85 else Pal.INK)
	elif info.get("comfort", -1.0) >= 0.0:
		_gmeter.text = tr("Komfort %d %%") % roundi(info.comfort)
	heading = info.get("heading", 0.0)
	target_bearing = info.get("bearing", INF)
	_target_label.text = info.get("target_text", "")
	_mission.text = info.get("mission_text", "")
	_prompt.text = info.get("prompt", "")
	# warnings
	_blink += get_process_delta_time()
	var warn := ""
	if a.stalled and not a.on_ground:
		warn = tr("STRÖMUNGSABRISS – Nase runter!")
	elif a.stress >= Aircraft.STRESS_WARN:
		warn = tr("Strukturbelastung kritisch!")
	elif info.get("storm", false):
		warn = tr("Sturmfront! Gebiet noch nicht freigeschaltet – kehr um.")
	elif a.fuel_empty and not a.on_ground:
		warn = tr("Treibstoff leer – Gleitflug!")
	elif info.get("terrain_warn", false):
		warn = tr("Gelände! Hochziehen!")
	_warn.text = warn
	_warn.visible = warn != "" and fmod(_blink, 0.8) < 0.55
	_compass.queue_redraw()
	_arrow.queue_redraw()


func _draw_compass() -> void:
	var w := _compass.size.x
	var h := _compass.size.y
	_compass.draw_style_box(UI.box(Color(Pal.CREAM, 0.82), 10, Pal.SAND, 2), Rect2(Vector2.ZERO, _compass.size))
	var font := get_theme_default_font()
	var deg := rad_to_deg(heading)
	var names := {0: "N", 45: "NO", 90: "O", 135: "SO", 180: "S", 225: "SW", 270: "W", 315: "NW"}
	for k in range(-90, 91, 5):
		var d := int(round(deg / 5.0)) * 5 + k
		var x := w * 0.5 + (d - deg) * (w / 180.0)
		if x < 8 or x > w - 8:
			continue
		var dn := posmod(d, 360)
		var tall := 10.0 if dn % 15 == 0 else 5.0
		_compass.draw_line(Vector2(x, h - 4), Vector2(x, h - 4 - tall), Pal.SLATE, 2)
		if names.has(dn):
			var s: String = names[dn]
			_compass.draw_string(font, Vector2(x - 8 * s.length(), 20), s, HORIZONTAL_ALIGNMENT_LEFT, -1, 17, Pal.INK)
	_compass.draw_line(Vector2(w * 0.5, 0), Vector2(w * 0.5, h), Pal.CORAL, 3)
	if target_bearing != INF:
		var rel := wrapf(rad_to_deg(target_bearing) - deg, -180.0, 180.0)
		var tx := clampf(w * 0.5 + rel * (w / 180.0), 6, w - 6)
		_compass.draw_circle(Vector2(tx, h - 8), 6, Pal.WARN)


func _draw_arrow() -> void:
	if target_bearing == INF:
		return
	var rel := target_bearing - heading
	var c := _arrow.size * 0.5
	var dir := Vector2(sin(rel), -cos(rel))
	var side := Vector2(-dir.y, dir.x)
	var pts := PackedVector2Array([c + dir * 24, c - dir * 14 + side * 14, c - dir * 6, c - dir * 14 - side * 14])
	_arrow.draw_colored_polygon(pts, Pal.CORAL)
	_arrow.draw_polyline(PackedVector2Array([pts[0], pts[1], pts[2], pts[3], pts[0]]), Pal.INK, 2)


func toast(text: String, kind := "info") -> void:
	var p := UI.panel(Color(Pal.CREAM, 0.94) if kind != "bad" else Color("ffe1d6"))
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label(text, 17, Pal.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	_toasts.add_child(p)
	while _toasts.get_child_count() > 4:
		_toasts.get_child(0).queue_free()
	var tw := create_tween()
	tw.tween_interval(4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
