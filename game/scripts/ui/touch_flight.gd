extends Control
## On-screen flight controls for phones and tablets: stick (pitch/roll), throttle lever,
## rudder buttons and action buttons. Handles multi-touch itself.

var flight: Node
var _stick_center := Vector2.ZERO
var _stick_vec := Vector2.ZERO
var _stick_touch := -1
var _thr_touch := -1
var _thr := -1.0
var _held := {}            # button id -> touch index
var _buttons: Array = []   # {id, rect, label, hold}


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	get_viewport().size_changed.connect(_layout)
	_layout()


func _layout() -> void:
	var s := get_viewport_rect().size
	var u := clampf(s.y / 9.0, 56.0, 96.0)
	_stick_center = Vector2(u * 2.2, s.y - u * 2.2)
	_buttons.clear()
	var right := s.x - u * 1.3
	_add("yaw_l", Rect2(u * 0.4, s.y - u * 0.95, u * 1.2, u * 0.8), "◀ " + tr("Seite"), true)
	_add("yaw_r", Rect2(u * 2.9, s.y - u * 0.95, u * 1.2, u * 0.8), tr("Seite") + " ▶", true)
	var col := s.x - u * 3.2
	_add("brake", Rect2(col, s.y - u * 1.0, u * 1.6, u * 0.8), tr("Bremse"), true)
	_add("reverse", Rect2(col, s.y - u * 1.9, u * 1.6, u * 0.8), tr("Umkehr"), true)
	_add("gear", Rect2(col, s.y - u * 2.8, u * 1.6, u * 0.8), tr("Fahrwerk"), false)
	_add("flaps", Rect2(col, s.y - u * 3.7, u * 1.6, u * 0.8), tr("Klappen"), false)
	_add("station", Rect2(s.x * 0.5 - u * 1.6, s.y - u * 1.0, u * 3.2, u * 0.8), tr("Station öffnen"), false)
	_add("menu", Rect2(s.x - u * 1.2, u * 0.2, u * 1.0, u * 0.8), "☰", false)
	_add("map", Rect2(s.x - u * 2.3, u * 0.2, u * 1.0, u * 0.8), tr("Karte"), false)
	_add("cam", Rect2(s.x - u * 3.4, u * 0.2, u * 1.0, u * 0.8), tr("Kamera"), false)
	_add("drop", Rect2(col - u * 1.8, s.y - u * 1.0, u * 1.6, u * 0.8), tr("Abwurf"), false)
	_add("chute", Rect2(col - u * 1.8, s.y - u * 1.9, u * 1.6, u * 0.8), tr("Schirm"), false)
	_add("booster", Rect2(col - u * 1.8, s.y - u * 2.8, u * 1.6, u * 0.8), tr("Booster"), false)
	_add("lights", Rect2(col - u * 1.8, s.y - u * 3.7, u * 1.6, u * 0.8), tr("Licht"), false)
	queue_redraw()


func _add(id: String, r: Rect2, label: String, hold: bool) -> void:
	_buttons.append({"id": id, "rect": r, "label": label, "hold": hold})


func _thr_rect() -> Rect2:
	var s := get_viewport_rect().size
	var u := clampf(s.y / 9.0, 56.0, 96.0)
	return Rect2(s.x - u * 1.2, s.y - u * 5.2, u * 0.9, u * 4.6)


func stick() -> Vector2:
	return Vector2(_stick_vec.x, _stick_vec.y)


func yaw() -> float:
	return (1.0 if _held.has("yaw_r") else 0.0) - (1.0 if _held.has("yaw_l") else 0.0)


func brake_held() -> bool:
	return _held.has("brake")


func reverse_held() -> bool:
	return _held.has("reverse")


func throttle_value() -> float:
	return _thr


func _input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventScreenTouch:
		if event.pressed:
			if _press(event.index, event.position):
				get_viewport().set_input_as_handled()
		else:
			_release(event.index)
	elif event is InputEventScreenDrag:
		if event.index == _stick_touch:
			_update_stick(event.position)
			get_viewport().set_input_as_handled()
		elif event.index == _thr_touch:
			_update_thr(event.position)
			get_viewport().set_input_as_handled()


func _press(idx: int, pos: Vector2) -> bool:
	var s := get_viewport_rect().size
	var u := clampf(s.y / 9.0, 56.0, 96.0)
	if pos.distance_to(_stick_center) < u * 1.6:
		_stick_touch = idx
		_update_stick(pos)
		return true
	if _thr_rect().grow(16).has_point(pos):
		_thr_touch = idx
		_update_thr(pos)
		return true
	for b in _buttons:
		if (b.rect as Rect2).has_point(pos):
			if b.id == "station" and not _station_visible():
				continue
			_held[b.id] = idx
			if not b.hold:
				_tap(b.id)
			queue_redraw()
			return true
	return false


func _release(idx: int) -> void:
	if idx == _stick_touch:
		_stick_touch = -1
		_stick_vec = Vector2.ZERO
	if idx == _thr_touch:
		_thr_touch = -1
	for k in _held.keys():
		if _held[k] == idx:
			_held.erase(k)
	queue_redraw()


func _update_stick(pos: Vector2) -> void:
	var s := get_viewport_rect().size
	var u := clampf(s.y / 9.0, 56.0, 96.0)
	var d := (pos - _stick_center) / (u * 1.3)
	if d.length() > 1.0:
		d = d.normalized()
	# drag down = nose up (pull the stick towards you)
	_stick_vec = Vector2(d.x, d.y)
	queue_redraw()


func _update_thr(pos: Vector2) -> void:
	var r := _thr_rect()
	_thr = clampf(1.0 - (pos.y - r.position.y) / r.size.y, 0.0, 1.0)
	queue_redraw()


func _station_visible() -> bool:
	if flight == null or flight.aircraft == null:
		return false
	var a: Aircraft = flight.aircraft
	return a.on_ground and a.ground_speed < 2.5 and not flight.world.airport_at(a.global_position).is_empty()


func _tap(id: String) -> void:
	var a: Aircraft = flight.aircraft
	match id:
		"gear": a.toggle_gear()
		"flaps": a.flaps = not a.flaps
		"station": flight.try_open_station()
		"menu": flight.open_pause.emit()
		"map": flight.open_map.emit()
		"cam": flight.cam.cycle()
		"drop": flight.drop_cargo()
		"chute": a.deploy_chute()
		"booster": a.fire_booster()
		"lights": a.lights_on = not a.lights_on


func _process(_d: float) -> void:
	if flight and flight.aircraft and _thr_touch < 0 and _thr >= 0.0:
		# keyboard may have changed throttle meanwhile
		pass
	queue_redraw()


func _draw() -> void:
	var s := get_viewport_rect().size
	var u := clampf(s.y / 9.0, 56.0, 96.0)
	var font := get_theme_default_font()
	draw_circle(_stick_center, u * 1.4, Color(Pal.CREAM, 0.25))
	draw_arc(_stick_center, u * 1.4, 0, TAU, 32, Color(Pal.INK, 0.5), 3)
	draw_circle(_stick_center + _stick_vec * u * 1.3, u * 0.5, Color(Pal.CORAL, 0.75))
	draw_string(font, _stick_center + Vector2(-u * 1.3, -u * 1.5), tr("Steuer"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Pal.CREAM)
	var r := _thr_rect()
	draw_rect(r, Color(Pal.CREAM, 0.3))
	var t: float = _thr if _thr >= 0.0 else (flight.aircraft.throttle if flight and flight.aircraft else 0.0)
	draw_rect(Rect2(r.position + Vector2(0, r.size.y * (1.0 - t)), Vector2(r.size.x, r.size.y * t)), Color(Pal.CORAL, 0.6))
	draw_rect(r, Color(Pal.INK, 0.6), false, 3)
	draw_string(font, r.position + Vector2(0, -8), tr("Gas"), HORIZONTAL_ALIGNMENT_LEFT, -1, 16, Pal.CREAM)
	for b in _buttons:
		if b.id == "station" and not _station_visible():
			continue
		var rr: Rect2 = b.rect
		var on := _held.has(b.id)
		draw_rect(rr, Color(Pal.TURQUOISE if not on else Pal.CORAL, 0.55))
		draw_rect(rr, Color(Pal.INK, 0.6), false, 2)
		draw_string(font, rr.position + Vector2(6, rr.size.y * 0.62), b.label, HORIZONTAL_ALIGNMENT_CENTER, rr.size.x - 12, 15, Pal.INK)
