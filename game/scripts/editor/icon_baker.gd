extends SubViewport
## Renders small catalog icons of parts, one per frame, and caches them for the session.

signal icon_ready(id: String, tex: Texture2D)

static var cache := {}

var _queue: Array = []
var _cam: Camera3D
var _holder: Node3D
var _busy := ""
var _wait := 0


func _ready() -> void:
	size = Vector2i(96, 96)
	own_world_3d = true
	transparent_bg = true
	render_target_update_mode = SubViewport.UPDATE_DISABLED
	var env := Environment.new()
	env.background_mode = Environment.BG_CLEAR_COLOR
	env.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	env.ambient_light_color = Color("fff3e2")
	env.ambient_light_energy = 0.8
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	var sun := DirectionalLight3D.new()
	sun.rotation_degrees = Vector3(-50, 40, 0)
	sun.light_energy = 0.08
	add_child(sun)
	_cam = Camera3D.new()
	_cam.fov = 30
	add_child(_cam)
	_holder = Node3D.new()
	add_child(_holder)


func request(id: String) -> void:
	if cache.has(id):
		icon_ready.emit(id, cache[id])
	elif not _queue.has(id) and _busy != id:
		_queue.append(id)


func _process(_d: float) -> void:
	if _busy != "":
		_wait -= 1
		if _wait <= 0:
			var img := get_texture().get_image()
			var tex := ImageTexture.create_from_image(img)
			cache[_busy] = tex
			icon_ready.emit(_busy, tex)
			_busy = ""
			render_target_update_mode = SubViewport.UPDATE_DISABLED
		return
	if _queue.is_empty():
		return
	_busy = _queue.pop_front()
	UI.clear(_holder)
	var p: Dictionary = EditorModel.single_group(_busy)[0]
	var mi := MeshInstance3D.new()
	mi.mesh = MeshGen.part_mesh(p)
	_holder.add_child(mi)
	var ab := mi.mesh.get_aabb()
	var c := ab.get_center()
	var r := maxf(ab.size.length() * 0.5, 0.3)
	var dir := Vector3(-1.0, 0.75, -1.3).normalized()
	_cam.position = c + dir * r / tan(deg_to_rad(15.0)) * 1.05
	_cam.look_at(c, Vector3.UP)
	render_target_update_mode = SubViewport.UPDATE_ALWAYS
	_wait = 2
