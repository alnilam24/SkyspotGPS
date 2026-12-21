extends Camera3D
## Flight cameras: smooth chase (default), free orbit, cockpit.

var target: Aircraft
var mode := "follow"
var dist := 14.0
var orbit_yaw := 0.0
var orbit_pitch := -0.25
var _vel_dir := Vector3.FORWARD
var _dragging := false
var _last_touch := {}


func _ready() -> void:
	near = 0.3
	far = Settings.view_distance * 1.3
	fov = 68.0
	EventBus.settings_changed.connect(func(): far = Settings.view_distance * 1.3)


func set_target(a: Aircraft) -> void:
	target = a
	var span := 4.0
	for p in a.design.parts:
		var bx: Array = PartGeo.box(p)
		span = maxf(span, absf((bx[0] as Transform3D).origin.x) + (bx[1] as Vector3).length())
		span = maxf(span, absf((bx[0] as Transform3D).origin.z) + (bx[1] as Vector3).length())
	dist = clampf(span * 2.4, 10.0, 60.0)
	snap()


func cycle() -> void:
	mode = {"follow": "orbit", "orbit": "cockpit", "cockpit": "follow"}[mode]
	EventBus.toast.emit(tr({"follow": "Verfolgerkamera", "orbit": "Freie Kamera (ziehen zum Drehen)", "cockpit": "Cockpit-Ansicht"}[mode]), "info")


func snap() -> void:
	if target == null:
		return
	var t := target.global_transform
	global_position = t.origin + t.basis * Vector3(0, dist * 0.3, dist)
	look_at(t.origin, Vector3.UP)


func _unhandled_input(event: InputEvent) -> void:
	if event is InputEventMouseButton:
		if event.button_index == MOUSE_BUTTON_RIGHT:
			_dragging = event.pressed
		elif event.button_index == MOUSE_BUTTON_WHEEL_UP and event.pressed:
			dist = maxf(dist * 0.9, 5.0)
		elif event.button_index == MOUSE_BUTTON_WHEEL_DOWN and event.pressed:
			dist = minf(dist * 1.1, 120.0)
	elif event is InputEventMouseMotion and _dragging:
		_rotate_orbit(event.relative)
	elif event is InputEventScreenDrag and mode == "orbit":
		_rotate_orbit(event.relative)


func _rotate_orbit(rel: Vector2) -> void:
	if mode == "follow":
		mode = "orbit"
	orbit_yaw -= rel.x * 0.006 * Settings.mouse_sens
	orbit_pitch = clampf(orbit_pitch - rel.y * 0.005 * Settings.mouse_sens, -1.3, 1.2)


func _process(delta: float) -> void:
	if target == null or not is_instance_valid(target):
		return
	var t := target.global_transform
	var center := t.origin + t.basis * target.center_of_mass
	match mode:
		"follow":
			var v := target.linear_velocity
			var fwd := -t.basis.z
			if v.length() > 8.0:
				_vel_dir = _vel_dir.slerp(v.normalized(), clampf(delta * 2.0, 0.0, 1.0))
			else:
				_vel_dir = _vel_dir.slerp(fwd, clampf(delta * 2.0, 0.0, 1.0))
			var back := -_vel_dir
			back.y = clampf(back.y, -0.6, 0.6)
			var desired := center + back.normalized() * dist + Vector3.UP * dist * 0.28
			var ground := 0.0
			if target.world:
				ground = maxf(target.world.height_at(desired.x, desired.z), 0.0)
			desired.y = maxf(desired.y, ground + 2.0)
			global_position = global_position.lerp(desired, clampf(delta * 5.0, 0.0, 1.0))
			look_at(center + _vel_dir * 6.0, Vector3.UP)
			fov = lerpf(fov, 68.0 + clampf(target.airspeed / 8.0, 0.0, 12.0), delta)
		"orbit":
			var dir := Vector3(sin(orbit_yaw) * cos(orbit_pitch), -sin(orbit_pitch), cos(orbit_yaw) * cos(orbit_pitch))
			global_position = center + dir * dist
			look_at(center, Vector3.UP)
		"cockpit":
			var ck := target.design.cockpit()
			var p := Vector3(0, 0.6, 0)
			if not ck.is_empty():
				p = Vector3(ck.pos[0], ck.pos[1] + 0.75, ck.pos[2] + 0.1)
			global_transform = Transform3D(t.basis, t * p)
			fov = 75.0
