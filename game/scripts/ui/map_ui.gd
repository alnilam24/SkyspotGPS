class_name MapUI
extends Control
## Full-screen map of the Brisenarchipel (key M): shaded islands, airports, active missions,
## own position and heading, range circle (research "map_range"), weather radar (research
## "radar" / "weather_info"), discoveries and a waypoint set by click or tap.
## The island image is baked once, a few rows per frame (bake_step), and then cached.

signal closed
signal waypoint_changed(p: Vector3)   # Vector3.INF = cleared

const RES := 320
const PANEL_W := 300.0

static var _img: Image
static var _tex: ImageTexture
static var _heights := PackedFloat32Array()
static var _row := 0
static var _tex_dirty := false

var terrain: Terrain
var weather_zones: Array = []
var plane_pos := Vector3.INF
var plane_heading := 0.0
var range_km := 0.0
var waypoint := Vector3.INF
var zoom := 0.05                 # pixels per metre
var center := Vector2.ZERO       # world x/z at the middle of the view

var _view: Control
var _info: RichTextLabel
var _selected := {}
var _press := Vector2.INF
var _dragging := false
var _touches := {}
var _pinch_d := 0.0
var _pinched := false
var _t := 0.0


# ------------------------------------------------------------------ baking
static func bake_step(t: Terrain, budget_ms := 4.0) -> bool:
	## Computes rows of the map image until the time budget is spent. Returns true when done.
	if _img == null:
		_img = Image.create(RES, RES, false, Image.FORMAT_RGB8)
		_heights.resize(RES * RES)
		_row = 0
	if _row >= RES:
		return true
	var t0 := Time.get_ticks_usec()
	var half := world_half()
	var step := half * 2.0 / RES
	while _row < RES and Time.get_ticks_usec() - t0 < budget_ms * 1000.0:
		var z := -half + (_row + 0.5) * step
		for i in RES:
			var x := -half + (i + 0.5) * step
			var h := t.height(x, z)
			_heights[_row * RES + i] = h
			var c := Pal.WATER_SHALLOW.lerp(Pal.WATER_DEEP, clampf(-h / 14.0, 0.0, 1.0))
			if h >= 0.0:
				var hl: float = _heights[_row * RES + i - 1] if i > 0 else h
				var hu: float = _heights[(_row - 1) * RES + i] if _row > 0 else h
				var slope := Vector2(h - hl, h - hu).length() / step
				c = t.color(x, z, h, clampf(slope, 0.0, 1.0))
				var shade := clampf(((h - hl) + (h - hu)) / step * 1.2, -0.3, 0.3)   # light from north-west
				c = c.lightened(shade) if shade > 0.0 else c.darkened(-shade)
			_img.set_pixel(i, _row, c)
		_row += 1
	_tex_dirty = true
	return _row >= RES


static func baked() -> bool:
	return _img != null and _row >= RES


static func world_half() -> float:
	return float(DB.world.get("size", 16000)) * 0.5


static func _texture() -> ImageTexture:
	if _img == null:
		return null
	if _tex == null:
		_tex = ImageTexture.create_from_image(_img)
	elif _tex_dirty:
		_tex.update(_img)
	_tex_dirty = false
	return _tex


# ------------------------------------------------------------------ setup
func setup(t: Terrain, opts: Dictionary) -> void:
	## opts: pos (Vector3), heading (rad), range_km, waypoint (Vector3), weather (Array)
	terrain = t
	plane_pos = opts.get("pos", Vector3.INF)
	plane_heading = float(opts.get("heading", 0.0))
	range_km = float(opts.get("range_km", 0.0))
	waypoint = opts.get("waypoint", Vector3.INF)
	weather_zones = opts.get("weather", [])
	if plane_pos != Vector3.INF:
		center = Vector2(plane_pos.x, plane_pos.z)


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(Pal.INK, 0.75)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)

	_view = Control.new()
	_view.clip_contents = true
	_view.mouse_filter = Control.MOUSE_FILTER_STOP
	add_child(_view)
	_view.draw.connect(_draw_map)
	_view.gui_input.connect(_view_input)

	var panel := UI.panel()
	add_child(panel)
	panel.name = "Side"
	var v := UI.vbox(8)
	panel.add_child(v)
	v.add_child(UI.title(tr("Karte · Brisenarchipel")))
	_info = UI.rich("", 15)
	_info.fit_content = true
	_info.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_info)
	var zh := UI.hbox(6)
	zh.add_child(UI.button("+", func(): _zoom_at(_view.size * 0.5, 1.4), 18))
	zh.add_child(UI.button("−", func(): _zoom_at(_view.size * 0.5, 1.0 / 1.4), 18))
	var me := UI.button(tr("Zu mir"), _center_on_plane, 15)
	me.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	zh.add_child(me)
	v.add_child(zh)
	v.add_child(UI.button(tr("Wegpunkt löschen"), func(): _set_waypoint(Vector3.INF), 15))
	v.add_child(UI.accent(UI.button(tr("Schließen (M)"), func(): closed.emit(), 17), Pal.MOSS))
	resized.connect(_layout)
	_layout()
	_update_info()


func _layout() -> void:
	var s := size if size.x > 0.0 else get_viewport_rect().size
	var side: Control = get_node("Side")
	var narrow := s.x < 820.0
	if narrow:
		# phones: map on top, panel below
		var ph := minf(240.0, s.y * 0.42)
		_view.position = Vector2(10, 10)
		_view.size = Vector2(s.x - 20, s.y - ph - 30)
		side.position = Vector2(10, s.y - ph - 10)
		side.size = Vector2(s.x - 20, ph)
	else:
		_view.position = Vector2(16, 16)
		_view.size = Vector2(s.x - PANEL_W - 48, s.y - 32)
		side.position = Vector2(s.x - PANEL_W - 16, 16)
		side.size = Vector2(PANEL_W, s.y - 32)
	var fit := minf(_view.size.x, _view.size.y) / (world_half() * 2.0)
	if zoom < fit:
		zoom = fit
	_clamp_center()


func _process(delta: float) -> void:
	_t += delta
	if not baked():
		bake_step(terrain, 10.0)
	_view.queue_redraw()


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("map") or event.is_action_pressed("pause"):
		get_viewport().set_input_as_handled()
		closed.emit()


# ------------------------------------------------------------------ coordinates
func w2s(p: Vector2) -> Vector2:
	return _view.size * 0.5 + (p - center) * zoom


func s2w(s: Vector2) -> Vector2:
	return center + (s - _view.size * 0.5) / zoom


func _clamp_center() -> void:
	var h := world_half()
	center = center.clamp(Vector2(-h, -h), Vector2(h, h))


func _zoom_at(at: Vector2, f: float) -> void:
	var before := s2w(at)
	var fit := minf(_view.size.x, _view.size.y) / (world_half() * 2.0)
	zoom = clampf(zoom * f, fit, 0.5)
	center += before - s2w(at)
	_clamp_center()


func _center_on_plane() -> void:
	if plane_pos != Vector3.INF:
		center = Vector2(plane_pos.x, plane_pos.z)
		zoom = maxf(zoom, 0.08)


# ------------------------------------------------------------------ input
func _view_input(event: InputEvent) -> void:
	if event is InputEventScreenTouch:
		if event.pressed:
			_touches[event.index] = event.position
		else:
			_touches.erase(event.index)
		if _touches.size() >= 2:
			_pinched = true
			_pinch_d = _touch_dist()
		elif _touches.is_empty():
			_pinch_d = 0.0
	elif event is InputEventScreenDrag:
		_touches[event.index] = event.position
		if _touches.size() >= 2:
			var d := _touch_dist()
			if _pinch_d > 0.0 and d > 0.0:
				var mid: Vector2 = (_touches.values()[0] + _touches.values()[1]) * 0.5
				_zoom_at(mid, d / _pinch_d)
			_pinch_d = d
	elif event is InputEventMagnifyGesture:
		_zoom_at(event.position, event.factor)
	elif event is InputEventPanGesture:
		center += event.delta * 12.0 / zoom
		_clamp_center()
	elif event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		if mb.button_index == MOUSE_BUTTON_WHEEL_UP and mb.pressed:
			_zoom_at(mb.position, 1.2)
		elif mb.button_index == MOUSE_BUTTON_WHEEL_DOWN and mb.pressed:
			_zoom_at(mb.position, 1.0 / 1.2)
		elif mb.button_index == MOUSE_BUTTON_RIGHT and mb.pressed:
			_set_waypoint(Vector3.INF)
		elif mb.button_index == MOUSE_BUTTON_LEFT:
			if mb.pressed:
				_press = mb.position
				_dragging = false
				if _touches.size() <= 1:
					_pinched = false
			else:
				if not _dragging and not _pinched and _press != Vector2.INF:
					_click(mb.position)
				_press = Vector2.INF
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _press != Vector2.INF and (mm.button_mask & MOUSE_BUTTON_MASK_LEFT) and not _pinched:
			if mm.position.distance_to(_press) > 8.0:
				_dragging = true
			if _dragging:
				center -= mm.relative / zoom
				_clamp_center()


func _touch_dist() -> float:
	if _touches.size() < 2:
		return 0.0
	var v: Array = _touches.values()
	return (v[0] as Vector2).distance_to(v[1])


func _click(s: Vector2) -> void:
	var best := {}
	var bd := 18.0
	for id in DB.airports:
		var ap: Dictionary = DB.airports[id]
		if ap.get("hidden", false) and not GameState.discovered.has(id):
			continue
		var p := DB.airport_pos(id)
		var d := w2s(Vector2(p.x, p.z)).distance_to(s)
		if d < bd:
			bd = d
			best = ap
	_selected = best
	if not best.is_empty():
		var p := DB.airport_pos(best.id)
		_set_waypoint(Vector3(p.x, p.y + 60.0, p.z))
	else:
		var w := s2w(s)
		_set_waypoint(Vector3(w.x, maxf(terrain.height(w.x, w.y), 0.0) + 150.0, w.y))
	Sfx.play("click")


func _set_waypoint(p: Vector3) -> void:
	waypoint = p
	if p == Vector3.INF:
		_selected = {}
	waypoint_changed.emit(p)
	_update_info()


# ------------------------------------------------------------------ info panel
static func island_research(island_id: String) -> String:
	for id in DB.research:
		if island_id in DB.research[id].get("islands", []):
			return id
	return ""


func _update_info() -> void:
	var t := GameState.time_of_day if GameState.creative_time < 0.0 else GameState.creative_time
	var lines: Array = []
	lines.append(tr("Tag %d · %02d:%02d Uhr") % [GameState.day, int(t), int(fmod(t, 1.0) * 60.0)])
	if plane_pos != Vector3.INF:
		var isl := terrain.island_at(plane_pos.x, plane_pos.z)
		lines.append(tr("Position: %s") % (tr(isl.name) if not isl.is_empty() else tr("offenes Meer")))
	if _has_range():
		lines.append("[color=#%s]○[/color] " % Pal.GOOD.to_html(false) + tr("Reichweite ca. %.1f km (innerer Kreis: hin und zurück)") % range_km)
	else:
		lines.append("[color=#%s]%s[/color]" % [Pal.SLATE.to_html(false), tr("Reichweitenkreis: Forschung „Reichweitenanzeige“")])
	if not _has_radar():
		lines.append("[color=#%s]%s[/color]" % [Pal.SLATE.to_html(false), tr("Wetter auf der Karte: Forschung „Wetterradar“")])
	lines.append("")
	if not _selected.is_empty():
		var ap := _selected
		var isl := DB.island_of(ap.id)
		lines.append("[b]%s[/b]  (%s)" % [tr(ap.name), tr(isl.name)])
		lines.append(tr("Piste %d m · %s") % [int(ap.length), tr(_surface_name(ap.surface))])
		lines.append(tr("Treibstoff %.2f T/l") % Economy.fuel_price(ap.id))
		if ap.get("hangar", false):
			lines.append(tr("Hangar vorhanden"))
		if not GameState.islands_unlocked.has(isl.id):
			lines.append("[color=#%s]%s[/color]" % [Pal.BAD.to_html(false), tr("Gesperrt – Sturmfront")])
		if plane_pos != Vector3.INF:
			var p := DB.airport_pos(ap.id)
			lines.append(tr("Entfernung %.1f km") % (Vector2(p.x - plane_pos.x, p.z - plane_pos.z).length() / 1000.0))
		lines.append("")
	elif waypoint != Vector3.INF and plane_pos != Vector3.INF:
		lines.append(tr("Wegpunkt: %.1f km") % (Vector2(waypoint.x - plane_pos.x, waypoint.z - plane_pos.z).length() / 1000.0))
		lines.append("")
	if not GameState.missions_active.is_empty():
		lines.append("[b]%s[/b]" % tr("Aufträge"))
		for m in GameState.missions_active:
			lines.append("[color=#%s]●[/color] %s → %s" % [Pal.CORAL.to_html(false), tr(m.name), _mission_goal_name(m)])
		lines.append("")
	lines.append("[color=#%s]%s[/color]" % [Pal.SLATE.to_html(false), tr("Tippen/Klicken: Wegpunkt setzen · Ziehen: verschieben · Rad/Zwei Finger: zoomen")])
	_info.text = "\n".join(lines)


func _mission_goal_name(m: Dictionary) -> String:
	if not m.target.is_empty():
		return tr("Markierung")
	var dest := MissionManager.current_destination(m)
	return tr(DB.airport(dest).name) if dest != "" else "?"


static func _surface_name(s: String) -> String:
	match s:
		"grass": return "Gras"   # i18n
		"asphalt": return "Asphalt"   # i18n
		"snow": return "Schnee"   # i18n
		"water": return "Wasser"   # i18n
		"dirt": return "Erde"   # i18n
	return s


func _has_range() -> bool:
	return plane_pos != Vector3.INF and (GameState.has_flag("map_range") or GameState.is_creative())


func _has_radar() -> bool:
	return GameState.has_flag("radar") or GameState.has_flag("weather_info") or GameState.is_creative()


# ------------------------------------------------------------------ drawing
func _draw_map() -> void:
	var v := _view
	var font := ThemeDB.fallback_font
	v.draw_rect(Rect2(Vector2.ZERO, v.size), Pal.WATER_DEEP)
	var half := world_half()
	var tex := _texture()
	if tex:
		var a := w2s(Vector2(-half, -half))
		v.draw_texture_rect(tex, Rect2(a, Vector2.ONE * half * 2.0 * zoom), false)
	if not baked():
		v.draw_string(font, Vector2(16, v.size.y - 16), tr("Karte wird gezeichnet … %d %%") % int(_row * 100.0 / RES), HORIZONTAL_ALIGNMENT_LEFT, -1, 15, Pal.CREAM)
	# grid every 2 km
	var g := -half
	while g <= half:
		var gc := Color(1, 1, 1, 0.10)
		v.draw_line(w2s(Vector2(g, -half)), w2s(Vector2(g, half)), gc, 1.0)
		v.draw_line(w2s(Vector2(-half, g)), w2s(Vector2(half, g)), gc, 1.0)
		g += 2000.0
	v.draw_rect(Rect2(w2s(Vector2(-half, -half)), Vector2.ONE * half * 2.0 * zoom), Color(Pal.CORAL, 0.6), false, 2.0)

	# weather radar
	if _has_radar():
		for z in weather_zones:
			var c := w2s(z.pos)
			var r: float = float(z.radius) * zoom
			var col := Color(0.35, 0.55, 0.85, 0.28)
			if z.type == "fog":
				col = Color(0.9, 0.9, 0.92, 0.35)
			elif z.type == "wind":
				col = Color(1.0, 1.0, 1.0, 0.18)
			v.draw_circle(c, r, col)
			v.draw_arc(c, r, 0, TAU, 48, Color(col, 0.7), 1.5)
			var dir: Vector2 = z.dir
			v.draw_line(c - dir * r * 0.4, c + dir * r * 0.4, Color(Pal.INK, 0.6), 2.0)
			v.draw_line(c + dir * r * 0.4, c + dir * r * 0.4 - dir.rotated(0.5) * 10.0, Color(Pal.INK, 0.6), 2.0)
			v.draw_line(c + dir * r * 0.4, c + dir * r * 0.4 - dir.rotated(-0.5) * 10.0, Color(Pal.INK, 0.6), 2.0)
			var label := {"rain": "Regen", "fog": "Nebel", "wind": "Gegenwind"}.get(z.type, z.type) as String   # i18n
			_text(v, font, c + Vector2(0, 5), tr(label), 13, Pal.INK, Color(Pal.CREAM, 0.7))

	# islands: names, locked storm fronts
	for isl in DB.islands.values():
		var cc: Array = isl.center
		var c := w2s(Vector2(cc[0], cc[1]))
		var r := float(isl.radius) * zoom
		if not GameState.islands_unlocked.has(isl.id):
			v.draw_circle(c, r * 1.15, Color(Pal.INK, 0.45))
			_dashed_circle(v, c, r * 1.6, Color(Pal.CORAL, 0.85), 2.0)
			_text(v, font, c + Vector2(0, -6), tr(isl.name), 15, Pal.CREAM, Color(Pal.INK, 0.8))
			var rid := island_research(isl.id)
			var need := tr("gesperrt") if rid == "" else tr("gesperrt · %s") % tr(DB.research[rid].name)
			_text(v, font, c + Vector2(0, 12), need, 12, Pal.SAND_LIGHT, Color(Pal.INK, 0.8))
		else:
			_text(v, font, c + Vector2(0, -r * 0.55 - 4), tr(isl.name), 15, Pal.INK, Color(Pal.CREAM, 0.75))

	# discoveries already found
	for d in DB.discoveries:
		if GameState.discovered.has(d.id):
			var p: Array = d.pos
			_text(v, font, w2s(Vector2(p[0], p[2])) + Vector2(0, 5), "★", 14, Pal.WARN, Color(Pal.INK, 0.6))

	# mission highlights
	var hot := {}
	for m in GameState.missions_active:
		if not m.target.is_empty():
			var p: Array = m.target.pos
			var tc := w2s(Vector2(p[0], p[2]))
			var pr := maxf(float(m.target.get("radius", 60.0)) * zoom, 7.0)
			v.draw_arc(tc, pr + sin(_t * 4.0) * 2.0, 0, TAU, 32, Pal.CORAL, 3.0)
			_text(v, font, tc + Vector2(0, -pr - 6), tr(m.name), 13, Pal.CORAL_DARK, Color(Pal.CREAM, 0.8))
		else:
			var dest := MissionManager.current_destination(m)
			if dest != "":
				hot[dest] = true
			if m.cargo != "" and MissionManager.pending_units(m, m.from) > 0:
				hot[m.from] = true

	# airports
	for id in DB.airports:
		var ap: Dictionary = DB.airports[id]
		if ap.get("hidden", false) and not GameState.discovered.has(id):
			continue
		var p := DB.airport_pos(id)
		var c := w2s(Vector2(p.x, p.z))
		var dir3 := Terrain.runway_dir(ap)
		var dir := Vector2(dir3.x, dir3.z).normalized()
		var half_len := maxf(float(ap.length) * 0.5 * zoom, 5.0)
		var locked := not GameState.islands_unlocked.has(DB.island_of(id).id)
		var rc := Pal.SLATE if locked else Pal.INK
		if ap.surface == "water":
			rc = Pal.GOOD.darkened(0.3)
		v.draw_line(c - dir * half_len, c + dir * half_len, Color(Pal.CREAM, 0.9), 6.0)
		v.draw_line(c - dir * half_len, c + dir * half_len, rc, 3.0)
		var dot := Pal.MOSS if ap.get("hangar", false) else Pal.TURQUOISE_DARK
		if hot.has(id):
			v.draw_arc(c, 11.0 + sin(_t * 4.0) * 2.0, 0, TAU, 24, Pal.CORAL, 3.0)
		v.draw_circle(c, 5.5, Pal.CREAM)
		v.draw_circle(c, 4.0, Pal.STONE if locked else dot)
		if _selected.get("id", "") == id:
			v.draw_arc(c, 15.0, 0, TAU, 24, Pal.WARN, 2.5)
		if zoom > 0.06 or hot.has(id) or _selected.get("id", "") == id or id == GameState.current_airport:
			_text(v, font, c + Vector2(0, 22), tr(ap.name), 12, Pal.INK, Color(Pal.CREAM, 0.8))

	# range circle
	if _has_range() and range_km > 0.0:
		var pc := w2s(Vector2(plane_pos.x, plane_pos.z))
		_dashed_circle(v, pc, range_km * 1000.0 * zoom, Pal.GOOD, 2.5)
		_dashed_circle(v, pc, range_km * 500.0 * zoom, Color(Pal.GOOD, 0.55), 1.5)
		_text(v, font, pc + Vector2(0, -range_km * 500.0 * zoom - 6), tr("hin und zurück"), 12, Pal.CREAM, Color(Pal.INK, 0.7))

	# waypoint
	if waypoint != Vector3.INF:
		var wc := w2s(Vector2(waypoint.x, waypoint.z))
		if plane_pos != Vector3.INF:
			v.draw_dashed_line(w2s(Vector2(plane_pos.x, plane_pos.z)), wc, Color(Pal.WARN, 0.9), 2.0, 8.0)
		v.draw_line(wc, wc + Vector2(0, -22), Pal.INK, 2.0)
		v.draw_colored_polygon(PackedVector2Array([wc + Vector2(0, -22), wc + Vector2(14, -17), wc + Vector2(0, -12)]), Pal.WARN)

	# own aircraft
	if plane_pos != Vector3.INF:
		var pc := w2s(Vector2(plane_pos.x, plane_pos.z))
		var f := Vector2(sin(plane_heading), -cos(plane_heading))
		var rgt := Vector2(-f.y, f.x)
		var tri := PackedVector2Array([pc + f * 13.0, pc - f * 8.0 + rgt * 8.0, pc - f * 4.0, pc - f * 8.0 - rgt * 8.0])
		v.draw_colored_polygon(tri, Pal.CORAL)
		v.draw_polyline(tri + PackedVector2Array([tri[0]]), Pal.CREAM, 2.0)

	# north arrow + scale bar
	v.draw_string(font, Vector2(18, 26), "N ↑", HORIZONTAL_ALIGNMENT_LEFT, -1, 18, Pal.CREAM)
	var km := 1000.0
	while km * zoom < 60.0:
		km *= 2.0
	var y := 60.0
	var x0 := 18.0
	v.draw_rect(Rect2(x0 - 6, y - 24, km * zoom + 12, 32), Color(Pal.INK, 0.55))
	v.draw_line(Vector2(x0, y), Vector2(x0 + km * zoom, y), Pal.CREAM, 3.0)
	v.draw_line(Vector2(x0, y - 5), Vector2(x0, y + 1), Pal.CREAM, 2.0)
	v.draw_line(Vector2(x0 + km * zoom, y - 5), Vector2(x0 + km * zoom, y + 1), Pal.CREAM, 2.0)
	v.draw_string(font, Vector2(x0, y - 8), "%d km" % int(km / 1000.0), HORIZONTAL_ALIGNMENT_LEFT, -1, 14, Pal.CREAM)


func _text(v: Control, font: Font, at: Vector2, s: String, sz: int, col: Color, outline: Color) -> void:
	var w := font.get_string_size(s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz).x
	var p := at - Vector2(w * 0.5, 0)
	v.draw_string_outline(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, 4, outline)
	v.draw_string(font, p, s, HORIZONTAL_ALIGNMENT_LEFT, -1, sz, col)


func _dashed_circle(v: Control, c: Vector2, r: float, col: Color, w: float) -> void:
	var n := clampi(int(r / 6.0), 16, 160)
	for i in range(0, n, 2):
		v.draw_arc(c, r, TAU * i / n, TAU * (i + 1) / n, 4, col, w)
