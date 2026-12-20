extends Node3D
## 3D side of the hangar editor: the hangar room, the aircraft being built (one mesh per part
## so parts can be highlighted), the placement ghost, attach-point dots, CoM/CoL/thrust
## markers, the drag view and the orbit camera. Mouse and touch input on the 3D view.

signal hover_changed(text: String)

var model: EditorModel
var tool := "select"                # select / build / paint
var ghost_group: Array = []
var ghost_rot := Quaternion.IDENTITY
var paint_color := "f08a6c"
var drag_view := false
var show_markers := true
var cam: Camera3D

var _plane_root: Node3D
var _part_nodes := {}               # uid -> {node, key}
var _ghost_root: Node3D
var _ghost_parts: Array = []        # placed ghost parts (aircraft space) or []
var _ghost_valid := false
var _dots: MultiMeshInstance3D
var _markers: Node3D
var _mirror_plane: MeshInstance3D
var _floor_y := 0.0
var _mat_sel: StandardMaterial3D
var _mat_ok: StandardMaterial3D
var _mat_bad: StandardMaterial3D
var _drag_mats := {}

# camera
var _yaw := -0.75
var _pitch := -0.35
var _dist := 14.0
var _target := Vector3.ZERO
var _rot_drag := false
var _pan_drag := false
var _touches := {}
var _touch_moved := 0.0
var _pinch_d := 0.0
var _last_mouse := Vector2.ZERO


func setup(m: EditorModel) -> void:
	model = m
	model.changed.connect(refresh)
	_build_room()
	_plane_root = Node3D.new()
	add_child(_plane_root)
	_ghost_root = Node3D.new()
	add_child(_ghost_root)
	_markers = Node3D.new()
	add_child(_markers)
	_dots = MultiMeshInstance3D.new()
	var mm := MultiMesh.new()
	mm.transform_format = MultiMesh.TRANSFORM_3D
	var sm := SphereMesh.new()
	sm.radius = 0.07
	sm.height = 0.14
	sm.radial_segments = 8
	sm.rings = 4
	mm.mesh = sm
	_dots.multimesh = mm
	var dm := StandardMaterial3D.new()
	dm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	dm.albedo_color = Pal.GOOD
	dm.no_depth_test = true
	_dots.material_override = dm
	add_child(_dots)
	_mat_sel = _flat(Color(1.0, 0.85, 0.3, 0.35))
	_mat_ok = _flat(Color(0.35, 0.85, 0.55, 0.55))
	_mat_bad = _flat(Color(0.95, 0.3, 0.3, 0.55))
	cam = Camera3D.new()
	cam.fov = 55
	cam.near = 0.05
	add_child(cam)
	cam.current = true
	reset_view()
	refresh()


static func _flat(c: Color) -> StandardMaterial3D:
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.albedo_color = c
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	return m


# ============================================================ room
func _build_room() -> void:
	var env := Environment.new()
	env.background_mode = Environment.BG_COLOR
	env.background_color = Color("a9d4d0")
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff3e2")
	env.ambient_light_energy = 0.55
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-62, 35, 0)
	sun.light_energy = 0.07
	sun.shadow_enabled = Settings.quality != "low"
	sun.directional_shadow_max_distance = 40.0
	add_child(sun)
	var g := MeshGen.new()
	# floor with a painted grid, walls and roof arches – an open-fronted wooden hangar
	g.box(Vector3(0, -0.05, 0), Vector3(30, 0.1, 30), Color("bfae8e"))
	for i in range(-7, 8):
		g.box(Vector3(i * 2.0, 0.005, 0), Vector3(0.04, 0.012, 30), Color("ad9c7c"))
		g.box(Vector3(0, 0.006, i * 2.0), Vector3(30, 0.012, 0.04), Color("ad9c7c"))
	g.box(Vector3(0, 0.01, 0), Vector3(0.08, 0.014, 30), Color("e7a28d"))      # centre line
	g.box(Vector3(0, 4.0, 15.0), Vector3(30, 8.0, 0.3), Color("b5855a"))       # back wall
	g.box(Vector3(-15.0, 4.0, 0), Vector3(0.3, 8.0, 30), Color("c49670"))      # side walls
	g.box(Vector3(15.0, 4.0, 0), Vector3(0.3, 8.0, 30), Color("c49670"))
	for i in range(-3, 4):
		g.box(Vector3(i * 4.5, 4.0, 14.7), Vector3(0.35, 8.0, 0.35), Color("8a6240"))
	g.box(Vector3(-10, 0.6, 13.5), Vector3(3.0, 1.2, 1.2), Color("7fcfc9"))     # workbench
	g.box(Vector3(10, 0.9, 13.2), Vector3(1.6, 1.8, 1.6), Color("f08a6c"))      # tool cabinet
	g.box(Vector3(11.8, 0.5, 12.6), Vector3(1.0, 1.0, 1.0), Color("e9d3a6"))    # crates
	g.box(Vector3(11.5, 1.5, 12.8), Vector3(0.8, 0.9, 0.8), Color("e9d3a6"))
	var mi := MeshInstance3D.new()
	mi.mesh = g.commit()
	add_child(mi)
	_mirror_plane = MeshInstance3D.new()
	var pm := QuadMesh.new()
	pm.size = Vector2(16, 6)
	_mirror_plane.mesh = pm
	_mirror_plane.material_override = _flat(Color(0.5, 0.75, 1.0, 0.12))
	_mirror_plane.rotation_degrees = Vector3(0, 90, 0)
	add_child(_mirror_plane)


# ============================================================ rendering the design
func refresh() -> void:
	if model == null:
		return
	_floor_y = -model.lowest_y() + 0.02 if model.design.count() > 0 else 1.2
	_plane_root.position = Vector3(0, _floor_y, 0)
	_ghost_root.position = _plane_root.position
	_markers.position = _plane_root.position
	var seen := {}
	var shares := model.drag_shares() if drag_view else {}
	for p in model.design.parts:
		seen[p.uid] = true
		var key := JSON.stringify([p.id, p.pos, p.rot, p.mir, p.color, p.get("params", {})])
		var e: Dictionary = _part_nodes.get(p.uid, {})
		if e.is_empty() or e.key != key:
			if not e.is_empty():
				e.node.queue_free()
			var n := _part_node(p)
			_plane_root.add_child(n)
			e = {"node": n, "key": key}
			_part_nodes[p.uid] = e
		var node: MeshInstance3D = e.node
		node.material_overlay = _mat_sel if model.selection.has(p.uid) else null
		node.material_override = _drag_mat(shares[p.uid]) if drag_view else null
	for uid in _part_nodes.keys():
		if not seen.has(uid):
			_part_nodes[uid].node.queue_free()
			_part_nodes.erase(uid)
	_mirror_plane.visible = model.mirror
	_mirror_plane.position = Vector3(model.mirror_x, _floor_y + 1.0, 0)
	_update_dots()
	_update_markers()


func _part_node(p: Dictionary) -> MeshInstance3D:
	var mi := MeshInstance3D.new()
	mi.mesh = MeshGen.part_mesh(p)
	mi.position = PartGeo.xform(p).origin    # part_mesh() already holds rotation + mirror
	var ol := MeshInstance3D.new()
	ol.mesh = MeshGen.outline_mesh(mi.mesh, 0.025)
	ol.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	mi.add_child(ol)
	var d := DB.part(p.id)
	if d.has("gear") and d.gear.retract and drag_view:
		mi.transparency = 0.6
	return mi


func _drag_mat(share: float) -> StandardMaterial3D:
	var k := int(round(share * 6.0))
	if not _drag_mats.has(k):
		var m := StandardMaterial3D.new()
		m.albedo_color = Color("7cc46d").lerp(Color("e0604f"), k / 6.0)
		m.roughness = 0.9
		_drag_mats[k] = m
	return _drag_mats[k]


func _update_dots() -> void:
	var pts: Array = model.free_attach_points() if tool == "build" else []
	_dots.multimesh.instance_count = pts.size()
	for i in pts.size():
		_dots.multimesh.set_instance_transform(i, Transform3D(Basis(), (pts[i].pos as Vector3) + _plane_root.position))
	_dots.visible = not pts.is_empty()


func _update_markers() -> void:
	UI.clear(_markers)
	if not show_markers or model.design.count() == 0:
		return
	var s := model.stats()
	_marker(s.com, Pal.WARN, "S")
	if s.has_lift:
		_marker(s.col, Pal.GOOD, "A")
	# thrust axis
	var engines: Array = s.engines
	for e in engines:
		var pos: Vector3 = e.pos
		var dir: Vector3 = e.dir
		var g := MeshGen.new()
		g.box(Vector3.ZERO, Vector3(0.05, 0.05, 2.0), Pal.CORAL)
		var mi := MeshInstance3D.new()
		mi.mesh = g.commit()
		mi.material_override = _flat(Color(Pal.CORAL, 0.8))
		mi.transform = Transform3D(Basis.looking_at(dir, Vector3.UP if absf(dir.y) < 0.9 else Vector3.RIGHT), pos + dir * 1.0)
		_markers.add_child(mi)


func _marker(pos: Vector3, col: Color, letter: String) -> void:
	var mi := MeshInstance3D.new()
	var sm := SphereMesh.new()
	sm.radius = 0.22
	sm.height = 0.44
	mi.mesh = sm
	var m := _flat(Color(col, 0.9))
	m.no_depth_test = true
	m.render_priority = 2
	mi.material_override = m
	mi.position = pos
	_markers.add_child(mi)
	var l := Label3D.new()
	l.text = letter
	l.font_size = 48
	l.pixel_size = 0.006
	l.no_depth_test = true
	l.billboard = BaseMaterial3D.BILLBOARD_ENABLED
	l.modulate = Pal.INK
	l.outline_modulate = Pal.CREAM
	l.position = pos + Vector3(0, 0.45, 0)
	_markers.add_child(l)


# ============================================================ ghost
func set_build(group: Array) -> void:
	ghost_group = group
	ghost_rot = Quaternion.IDENTITY
	tool = "build" if not group.is_empty() else "select"
	_ghost_parts = []
	_draw_ghost()
	_update_dots()


func set_tool(t: String) -> void:
	tool = t
	if t != "build":
		ghost_group = []
		_ghost_parts = []
		_draw_ghost()
	_update_dots()


func rotate_ghost(axis: Vector3) -> void:
	ghost_rot = (Quaternion(axis, PI * 0.5) * ghost_rot).normalized()
	_update_hover(_last_mouse)


func _draw_ghost() -> void:
	UI.clear(_ghost_root)
	if _ghost_parts.is_empty():
		return
	var all := model.with_mirror(_ghost_parts)
	for p in all:
		var mi := MeshInstance3D.new()
		mi.mesh = MeshGen.part_mesh(p)
		mi.position = PartGeo.xform(p).origin    # part_mesh() already holds rotation + mirror
		mi.material_override = _mat_ok if _ghost_valid else _mat_bad
		mi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		_ghost_root.add_child(mi)


func _ray(screen: Vector2) -> Array:
	var o := cam.project_ray_origin(screen) - _plane_root.position
	var d := cam.project_ray_normal(screen)
	return [o, d]


func _update_hover(screen: Vector2) -> void:
	_last_mouse = screen
	var r := _ray(screen)
	if tool == "build" and not ghost_group.is_empty():
		var placed: Array = []
		if model.design.count() == 0:
			placed = EditorModel.place_free(ghost_group, ghost_rot, Vector3.ZERO)
		else:
			var hit := model.pick(r[0], r[1])
			if not hit.is_empty():
				var target := model.nearest_attach(hit.uid, hit.point)
				if not target.is_empty():
					placed = EditorModel.snap_group(ghost_group, ghost_rot, target)
		_ghost_parts = placed
		var reason := ""
		if not placed.is_empty():
			reason = model.check_place(model.with_mirror(placed))
		_ghost_valid = not placed.is_empty() and reason == ""
		_draw_ghost()
		var name := tr(DB.part(ghost_group[0].id).name)
		if placed.is_empty():
			hover_changed.emit(tr("%s: auf ein Teil zeigen, um anzudocken") % name)
		elif reason != "":
			hover_changed.emit(name + " – " + reason)
		else:
			hover_changed.emit(tr("%s: klicken zum Einbauen (%s)") % [name, Economy.format_money(_ghost_price())])
	else:
		var hit2 := model.pick(r[0], r[1])
		if hit2.is_empty():
			hover_changed.emit("")
		else:
			var p := model.design.find(hit2.uid)
			hover_changed.emit("%s · %s" % [tr(DB.part(p.id).name), Economy.format_money(PartGeo.price(p))])


func _ghost_price() -> int:
	var c := 0
	for p in model.with_mirror(_ghost_parts):
		c += PartGeo.price(p)
	return c


func _click(screen: Vector2, shift: bool) -> void:
	var r := _ray(screen)
	match tool:
		"build":
			_update_hover(screen)
			if _ghost_parts.is_empty():
				return
			if not _ghost_valid:
				Sfx.play("error")
				EventBus.toast.emit(model.check_place(model.with_mirror(_ghost_parts)), "warn")
				return
			var uids := model.add_parts(model.with_mirror(_ghost_parts))
			if not uids.is_empty():
				Sfx.play("snap")
				EventBus.design_changed.emit()
			_update_hover(screen)
		"paint":
			var hit := model.pick(r[0], r[1])
			if not hit.is_empty() and model.paint([hit.uid], paint_color):
				Sfx.play("pop")
		_:
			var hit2 := model.pick(r[0], r[1])
			model.select(hit2.get("uid", -1), shift)
			Sfx.play("click")


# ============================================================ camera & input
func reset_view() -> void:
	_yaw = -0.75
	_pitch = -0.32
	var ab := model.bounds() if model and model.design.count() > 0 else AABB(Vector3(-2, -1, -3), Vector3(4, 2, 6))
	_dist = clampf(ab.get_longest_axis_size() * 1.6, 6.0, 40.0)
	_target = ab.get_center() + Vector3(0, _floor_y if model else 1.2, 0)
	_apply_cam()


func _apply_cam() -> void:
	_pitch = clampf(_pitch, -1.45, 0.25)
	_dist = clampf(_dist, 2.5, 60.0)
	_target = _target.clamp(Vector3(-14, 0.2, -14), Vector3(14, 7.5, 14))
	var off := Vector3(0, 0, _dist).rotated(Vector3.RIGHT, _pitch).rotated(Vector3.UP, _yaw)
	cam.position = _target + off
	cam.look_at(_target, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if not visible:
		return
	if event is InputEventMouse and event.device == InputEvent.DEVICE_ID_EMULATION:
		return     # touch is handled directly below
	if event is InputEventMouseButton:
		var mb := event as InputEventMouseButton
		match mb.button_index:
			MOUSE_BUTTON_LEFT:
				if mb.pressed:
					_click(mb.position, mb.shift_pressed or mb.ctrl_pressed)
			MOUSE_BUTTON_RIGHT:
				if mb.pressed:
					_touch_moved = 0.0
				_rot_drag = mb.pressed
				if not mb.pressed and tool == "build" and _touch_moved < 4.0:
					set_tool("select")     # right click (without dragging) cancels building
			MOUSE_BUTTON_MIDDLE:
				_pan_drag = mb.pressed
			MOUSE_BUTTON_WHEEL_UP:
				if mb.pressed:
					_dist *= 0.9
					_apply_cam()
			MOUSE_BUTTON_WHEEL_DOWN:
				if mb.pressed:
					_dist *= 1.1
					_apply_cam()
	elif event is InputEventMouseMotion:
		var mm := event as InputEventMouseMotion
		if _rot_drag:
			_touch_moved += mm.relative.length()
			_yaw -= mm.relative.x * 0.008 * Settings.mouse_sens
			_pitch -= mm.relative.y * 0.008 * Settings.mouse_sens
			_apply_cam()
		elif _pan_drag:
			_pan(mm.relative)
		else:
			_update_hover(mm.position)
	elif event is InputEventScreenTouch:
		_touch(event as InputEventScreenTouch)
	elif event is InputEventScreenDrag:
		_touch_drag(event as InputEventScreenDrag)
	elif event is InputEventMagnifyGesture:
		_dist /= (event as InputEventMagnifyGesture).factor
		_apply_cam()
	elif event is InputEventPanGesture:
		_pan((event as InputEventPanGesture).delta * 8.0)


func _pan(rel: Vector2) -> void:
	var right := cam.global_transform.basis.x
	var up := cam.global_transform.basis.y
	_target += (-right * rel.x + up * rel.y) * _dist * 0.0018
	_apply_cam()


## Touch: tap = click (place / select / paint); one finger drag = orbit; two fingers = zoom + pan.
func _touch(e: InputEventScreenTouch) -> void:
	if e.pressed:
		_touches[e.index] = e.position
		if _touches.size() == 1:
			_touch_moved = 0.0
			_update_hover(e.position)
		elif _touches.size() == 2:
			var v: Array = _touches.values()
			_pinch_d = (v[0] as Vector2).distance_to(v[1])
	else:
		var was_tap := _touches.size() == 1 and _touch_moved < 12.0
		_touches.erase(e.index)
		if was_tap:
			_click(e.position, false)
		_touch_moved = 999.0 if not _touches.is_empty() else _touch_moved


func _touch_drag(e: InputEventScreenDrag) -> void:
	_touches[e.index] = e.position
	_touch_moved += e.relative.length()
	if _touches.size() == 1:
		_yaw -= e.relative.x * 0.01
		_pitch -= e.relative.y * 0.01
		_apply_cam()
	elif _touches.size() == 2:
		var v: Array = _touches.values()
		var d := (v[0] as Vector2).distance_to(v[1])
		if _pinch_d > 0.0:
			_dist *= _pinch_d / maxf(d, 1.0)
		_pinch_d = d
		_pan(e.relative * 0.5)
