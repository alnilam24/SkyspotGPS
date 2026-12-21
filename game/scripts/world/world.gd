class_name World
extends Node3D
## The Brisenarchipel: terrain chunks with LOD + streamed collision, water, sky with day/night,
## weather zones, wind, trees, buildings, runways and discoveries.

const CHUNK := 400.0

var terrain: Terrain
var env: Environment
var sun: DirectionalLight3D
var sky_mat: ProceduralSkyMaterial
var weather_zones: Array = []          # {type, pos:Vector2, radius, dir:Vector2, strength}
var global_wind := Vector3.ZERO
var focus := Vector3.ZERO              # camera / aircraft position for streaming and effects
var chunks := {}                       # Vector2i -> {lod1, lod0, body, built}
var _tree_hash := {}
var _pending: Array = []
var _stream_timer := 0.0
var _windsocks: Array = []
var _balloons := {}                    # discovery id -> node
var _rain: CPUParticles3D
var _markers := Node3D.new()
var _fx_fog := 0.0
var _in_storm := false
var _lod0_radius := 1300.0
var _cell := 16.0
var _base_fog := 0.0005
var _lightning := 0.0


func _ready() -> void:
	terrain = Terrain.new()
	_lod0_radius = {"low": 900.0, "mid": 1300.0, "high": 1800.0}[Settings.quality]
	_cell = {"low": 25.0, "mid": 16.0, "high": 12.5}[Settings.quality]
	_build_environment()
	_build_water()
	EventBus.settings_changed.connect(func(): _base_fog = 3.2 / Settings.view_distance)
	_build_chunks_lod1()
	_build_static_props()
	_build_clouds()
	_build_balloons()
	_build_rain()
	add_child(_markers)
	generate_weather()
	update_daylight()


# ============================================================ queries used by the aircraft
func height_at(x: float, z: float) -> float:
	return terrain.height(x, z)


func surface_at(p: Vector3) -> String:
	return terrain.surface(p.x, p.z, p.y)


func density_at(p: Vector3) -> float:
	return Aero.air_density(p.y, terrain.temp_factor(p.x, p.z))


func wind_at(p: Vector3) -> Vector3:
	var w := global_wind
	for isl in DB.islands.values():
		var c: Array = isl.center
		var d := Vector2(p.x - c[0], p.z - c[1]).length() / float(isl.radius)
		if d < 1.6:
			var iw: Array = isl.wind
			w += Vector3(iw[0], 0, iw[1]) * (1.0 - smoothstep(1.0, 1.6, d))
	for z in weather_zones:
		var dd := Vector2(p.x, p.z).distance_to(z.pos)
		if dd < z.radius:
			var k: float = 1.0 - smoothstep(z.radius * 0.6, z.radius, dd)
			if z.type == "wind":
				w += Vector3(z.dir.x, 0, z.dir.y) * float(z.strength) * k
			elif z.type == "rain":
				w += Vector3(z.dir.x, 0, z.dir.y) * 3.0 * k
	# less wind close to the ground
	var agl := p.y - maxf(terrain.height(p.x, p.z), 0.0)
	return w * clampf(0.35 + agl / 120.0, 0.35, 1.0)


## Storm fronts around locked islands and the archipelago edge turn the plane around instead
## of destroying it: returns the horizontal direction to fly (length 0..1 = strength).
## It is applied as a steering push, not as wind, so it never adds airspeed.
func push_at(p: Vector3) -> Vector3:
	var out := Vector3.ZERO
	for isl in DB.islands.values():
		if GameState.islands_unlocked.has(isl.id):
			continue
		var c: Array = isl.center
		var d := Vector2(p.x - c[0], p.z - c[1]).length() / float(isl.radius)
		if d < 1.6:
			out += Vector3(p.x - c[0], 0, p.z - c[1]).normalized() * (1.0 - smoothstep(1.15, 1.6, d))
	var e := edge_factor(p)
	if e > 0.0:
		out += -Vector3(p.x, 0, p.z).normalized() * e
	return out.limit_length(1.0)


## 0 inside the archipelago, rising to 1 at the map border (size/2).
func edge_factor(p: Vector3) -> float:
	var half := float(DB.world.get("size", 16000)) * 0.5
	var d := maxf(absf(p.x), absf(p.z))
	return smoothstep(half - 700.0, half, d)


func turbulence_at(p: Vector3) -> float:
	var t := 0.0
	var isl := terrain.island_at(p.x, p.z)
	if not isl.is_empty():
		var agl := p.y - maxf(terrain.height(p.x, p.z), 0.0)
		t += float(isl.get("turbulence", 0.0)) * clampf(1.0 - agl / 350.0, 0.0, 1.0) * 0.12
		if not GameState.islands_unlocked.has(isl.id):
			t += 0.12
	for z in weather_zones:
		if z.type in ["rain", "wind"] and Vector2(p.x, p.z).distance_to(z.pos) < z.radius:
			t += 0.06
	return t


func tree_hit(p: Vector3) -> bool:
	var key := Vector2i(floori(p.x / 50.0), floori(p.z / 50.0))
	for t in _tree_hash.get(key, []):
		if Vector2(p.x - t.x, p.z - t.y).length() < t.z * 0.5 and p.y < t.w:
			return true
	return false


func airport_at(p: Vector3, margin := 60.0) -> Dictionary:
	for ap in DB.airports.values():
		var uv := Terrain.runway_uv(ap, p.x, p.z)
		if absf(uv.x) < float(ap.length) * 0.5 + margin and absf(uv.y) < float(ap.width) * 0.5 + margin + 40.0:
			if absf(p.y - float(ap.elev)) < 25.0:
				return ap
	return {}


# ============================================================ environment
func _build_environment() -> void:
	env = Environment.new()
	env.background_mode = Environment.BG_SKY
	sky_mat = ProceduralSkyMaterial.new()
	sky_mat.sky_curve = 0.12
	sky_mat.ground_bottom_color = Pal.WATER_DEEP
	sky_mat.ground_horizon_color = Color("bfe6e8")
	sky_mat.sun_angle_max = 20.0
	var sky := Sky.new()
	sky.sky_material = sky_mat
	sky.radiance_size = Sky.RADIANCE_SIZE_64
	env.sky = sky
	env.ambient_light_source = Environment.AMBIENT_SOURCE_SKY
	env.ambient_light_sky_contribution = 0.6
	env.ambient_light_color = Color("f4e6d0")
	env.ambient_light_energy = 0.7
	env.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	env.tonemap_exposure = 1.0
	env.fog_enabled = true
	env.fog_light_color = Color("cfe9ec")
	env.fog_sky_affect = 0.35
	_base_fog = 3.2 / Settings.view_distance
	env.fog_density = _base_fog
	var we := WorldEnvironment.new()
	we.environment = env
	add_child(we)
	sun = DirectionalLight3D.new()
	sun.light_color = Color("fff1d6")
	sun.shadow_enabled = Settings.quality != "low"
	sun.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	sun.directional_shadow_max_distance = Settings.shadow_distance()
	sun.shadow_bias = 0.08
	add_child(sun)


func _build_water() -> void:
	var water := MeshInstance3D.new()
	var pm := PlaneMesh.new()
	pm.size = Vector2(48000, 48000)
	water.mesh = pm
	var mat := ShaderMaterial.new()
	mat.shader = load("res://shaders/water.gdshader")
	water.material_override = mat
	water.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(water)
	var bed := MeshInstance3D.new()
	var pm2 := PlaneMesh.new()
	pm2.size = Vector2(48000, 48000)
	bed.mesh = pm2
	var m2 := StandardMaterial3D.new()
	m2.albedo_color = Pal.WATER_DEEP.darkened(0.3)
	m2.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	bed.material_override = m2
	bed.position.y = terrain.sea_floor + 0.5
	add_child(bed)


# ============================================================ terrain chunks
func _chunk_keys() -> Array:
	var keys := {}
	for isl in DB.islands.values():
		if isl.biome == "sea":
			continue
		var c: Array = isl.center
		var r := float(isl.radius) * 1.3
		for ix in range(floori((c[0] - r) / CHUNK), floori((c[0] + r) / CHUNK) + 1):
			for iz in range(floori((c[1] - r) / CHUNK), floori((c[1] + r) / CHUNK) + 1):
				keys[Vector2i(ix, iz)] = true
	return keys.keys()


func _build_chunks_lod1() -> void:
	var tree_meshes := {}
	for kind in ["conifer", "snowpine", "round", "cactus", "palm", "rock"]:
		tree_meshes[kind] = WorldProps.tree_mesh(kind)
	for key in _chunk_keys():
		var x0: float = key.x * CHUNK
		var z0: float = key.y * CHUNK
		# skip chunks that are completely under water
		var any_land := false
		for sx in 5:
			for sz in 5:
				if terrain.height(x0 + sx * CHUNK / 4.0, z0 + sz * CHUNK / 4.0) > -4.0:
					any_land = true
					break
			if any_land:
				break
		if not any_land:
			continue
		var lod1 := MeshInstance3D.new()
		lod1.mesh = _chunk_mesh(x0, z0, CHUNK / 8.0, 8)
		lod1.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(lod1)
		chunks[key] = {"lod1": lod1, "lod0": null, "body": null}
		_place_trees(key, x0, z0, tree_meshes)


func _chunk_mesh(x0: float, z0: float, cell: float, n: int) -> ArrayMesh:
	var hs := PackedFloat32Array()
	hs.resize((n + 1) * (n + 1))
	for iz in n + 1:
		for ix in n + 1:
			hs[iz * (n + 1) + ix] = terrain.height(x0 + ix * cell, z0 + iz * cell)
	var verts := PackedVector3Array()
	var norms := PackedVector3Array()
	var cols := PackedColorArray()
	verts.resize(n * n * 6)
	norms.resize(n * n * 6)
	cols.resize(n * n * 6)
	var k := 0
	for iz in n:
		for ix in n:
			var x := x0 + ix * cell
			var z := z0 + iz * cell
			var a := Vector3(x, hs[iz * (n + 1) + ix], z)
			var b := Vector3(x + cell, hs[iz * (n + 1) + ix + 1], z)
			var c := Vector3(x + cell, hs[(iz + 1) * (n + 1) + ix + 1], z + cell)
			var d := Vector3(x, hs[(iz + 1) * (n + 1) + ix], z + cell)
			for t in [[a, b, c], [a, c, d]]:
				var p0: Vector3 = t[0]
				var p1: Vector3 = t[1]
				var p2: Vector3 = t[2]
				var nrm := (p2 - p0).cross(p1 - p0).normalized()
				if nrm.y < 0.0:
					nrm = -nrm
				var cen := (p0 + p1 + p2) / 3.0
				var col := terrain.color(cen.x, cen.z, cen.y, 1.0 - nrm.y)
				# Godot front faces are clockwise seen from above: a, b, c runs clockwise from +y
				verts[k] = p0
				verts[k + 1] = p1
				verts[k + 2] = p2
				for j in 3:
					norms[k + j] = nrm
					cols[k + j] = col
				k += 3
	var arr := []
	arr.resize(Mesh.ARRAY_MAX)
	arr[Mesh.ARRAY_VERTEX] = verts
	arr[Mesh.ARRAY_NORMAL] = norms
	arr[Mesh.ARRAY_COLOR] = cols
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arr)
	m.surface_set_material(0, MeshGen.material())
	return m


func _build_lod0(key: Vector2i) -> void:
	var ch: Dictionary = chunks[key]
	if ch.lod0 != null:
		return
	var n := int(CHUNK / _cell)
	var m := _chunk_mesh(key.x * CHUNK, key.y * CHUNK, _cell, n)
	var mi := MeshInstance3D.new()
	mi.mesh = m
	add_child(mi)
	var body := StaticBody3D.new()
	body.collision_layer = 1
	var cs := CollisionShape3D.new()
	cs.shape = m.create_trimesh_shape()
	body.add_child(cs)
	add_child(body)
	ch.lod0 = mi
	ch.body = body
	(ch.lod1 as MeshInstance3D).visible = false


func _drop_lod0(key: Vector2i) -> void:
	var ch: Dictionary = chunks[key]
	if ch.lod0 == null:
		return
	ch.lod0.queue_free()
	ch.body.queue_free()
	ch.lod0 = null
	ch.body = null
	(ch.lod1 as MeshInstance3D).visible = true


## Build collision + detail around a point right now (spawning).
func ensure_around(p: Vector3, radius := 600.0) -> void:
	focus = p
	for key in chunks:
		var c := Vector2((key.x + 0.5) * CHUNK, (key.y + 0.5) * CHUNK)
		if c.distance_to(Vector2(p.x, p.z)) < radius + CHUNK * 0.7:
			_build_lod0(key)


func stream(p: Vector3, delta: float) -> void:
	focus = p
	_stream_timer -= delta
	if _stream_timer <= 0.0:
		_stream_timer = 0.3
		_pending.clear()
		var fp := Vector2(p.x, p.z)
		for key in chunks:
			var c := Vector2((key.x + 0.5) * CHUNK, (key.y + 0.5) * CHUNK)
			var d := c.distance_to(fp)
			if d < _lod0_radius:
				if chunks[key].lod0 == null:
					_pending.append([d, key])
			elif d > _lod0_radius + 500.0:
				_drop_lod0(key)
		_pending.sort_custom(func(a, b): return a[0] < b[0])
	if not _pending.is_empty():
		var item: Array = _pending.pop_front()
		_build_lod0(item[1])


# ============================================================ trees
func _place_trees(key: Vector2i, x0: float, z0: float, meshes: Dictionary) -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(key)
	var step := 28.0
	var per_kind := {}
	var dens := Settings.tree_density()
	for gx in int(CHUNK / step):
		for gz in int(CHUNK / step):
			var x := x0 + gx * step + rng.randf_range(0, step)
			var z := z0 + gz * step + rng.randf_range(0, step)
			var isl := terrain.island_at(x, z)
			if isl.is_empty():
				continue
			var roll := rng.randf()
			var kind := ""
			var p := 0.0
			match isl.biome:
				"forest": kind = "conifer"; p = 0.5
				"green": kind = "round"; p = 0.07
				"desert": kind = "cactus"; p = 0.025
				"snow": kind = "snowpine"; p = 0.18
				"volcano": kind = "conifer"; p = 0.08
				"rock": kind = "rock"; p = 0.05
			if roll > p * dens:
				continue
			var h := terrain.height(x, z)
			if h < 5.0:
				continue
			if isl.biome == "snow" and h > 320.0:
				continue
			if isl.biome == "forest" and h > 380.0:
				continue
			if isl.biome == "volcano" and h > 200.0:
				continue
			if isl.biome == "desert" and h < 12.0 and rng.randf() < 0.5:
				kind = "palm"
			var hx := terrain.height(x + 6.0, z)
			if absf(hx - h) > 6.0:
				continue
			var blocked := false
			for ap in isl.get("airports", []):
				if Terrain.runway_blend(ap, x, z, 90.0, 40.0) > 0.0:
					blocked = true
			for f in isl.get("features", []):
				if Vector2(x - f.pos[0], z - f.pos[1]).length() < 110.0:
					blocked = true
			if blocked:
				continue
			var s := rng.randf_range(0.8, 1.35)
			var t := Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * s), Vector3(x, h - 0.3, z))
			if not per_kind.has(kind):
				per_kind[kind] = []
			per_kind[kind].append(t)
			if kind in ["conifer", "snowpine", "round", "palm"]:
				var hk := Vector2i(floori(x / 50.0), floori(z / 50.0))
				if not _tree_hash.has(hk):
					_tree_hash[hk] = []
				_tree_hash[hk].append(Vector4(x, z, 4.0 * s, h + 9.0 * s))
	for kind in per_kind:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = meshes[kind]
		var list: Array = per_kind[kind]
		mm.instance_count = list.size()
		for i in list.size():
			mm.set_instance_transform(i, list[i])
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		mmi.visibility_range_end = {"low": 1100.0, "mid": 1800.0, "high": 2600.0}[Settings.quality]
		add_child(mmi)


# ============================================================ buildings & runways
func _build_static_props() -> void:
	for isl in DB.islands.values():
		var g := MeshGen.new()
		var rng := RandomNumberGenerator.new()
		rng.seed = int(isl.seed) * 7
		for ap in isl.get("airports", []):
			WorldProps.runway(g, ap)
			var dir := Terrain.runway_dir(ap)
			var side := Vector3(-dir.z, 0, dir.x)
			var c := Vector3(ap.pos[0], float(ap.elev), ap.pos[1])
			var hw := float(ap.width) * 0.5
			var hl := float(ap.length) * 0.5
			var face := atan2(-side.x, -side.z)     # buildings face the runway
			if ap.surface == "water":
				var dock := c + side * (hw + 20.0)
				dock.y = 0.0
				g.box(dock + Vector3(0, 0.6, 0), Vector3(10, 0.6, 18), Pal.WOOD)
				WorldProps.fuel_tank(g, dock + Vector3(2, 0.9, 6))
				_add_windsock(dock + side * 6.0 + Vector3(0, 0.9, -6))
				continue
			if ap.hangar:
				WorldProps.hangar(g, c + side * (hw + 48.0) - dir * hl * 0.3, face)
			WorldProps.tower(g, c + side * (hw + 30.0) + dir * minf(hl * 0.15, 60.0))
			WorldProps.fuel_tank(g, c + side * (hw + 26.0) + dir * minf(hl * 0.35, 110.0))
			WorldProps.board(g, c + side * (hw + 18.0) - dir * minf(hl * 0.05, 20.0), face)
			_add_windsock(c + side * (hw + 12.0) + dir * (hl - 30.0))
		for f in isl.get("features", []):
			var fp: Array = f.pos
			var h := terrain.height(fp[0], fp[1])
			var pos := Vector3(fp[0], h, fp[1])
			match f.type:
				"village":
					for i in int(f.get("count", 6)):
						var a := rng.randf() * TAU
						var r := rng.randf_range(14.0, 62.0)
						var hp := Vector3(fp[0] + cos(a) * r, 0, fp[1] + sin(a) * r)
						hp.y = terrain.height(hp.x, hp.z)
						var walls := [Pal.CREAM, Pal.SAND_LIGHT, Color("f6c6b3"), Color("bfe3df"), Color("f3e2a9")]
						var roofs := [Pal.CORAL_DARK, Pal.SLATE, Pal.MOSS_DARK, Pal.CORAL]
						if isl.biome == "snow":
							roofs = [Pal.SNOW]
						WorldProps.house(g, hp, rng.randf() * TAU, walls[rng.randi() % walls.size()], roofs[rng.randi() % roofs.size()],
							Vector3(rng.randf_range(6, 10), rng.randf_range(4, 6), rng.randf_range(7, 12)))
				"farm": WorldProps.barn(g, pos, rng.randf() * TAU)
				"mill": WorldProps.mill(g, pos)
				"lighthouse": WorldProps.lighthouse(g, pos)
				"pier": WorldProps.pier(g, Vector3(fp[0], 0, fp[1]))
				"platform": WorldProps.platform(g, Vector3(fp[0], 0, fp[1]))
				"station": WorldProps.station(g, pos)
				"weather_station": WorldProps.weather_station(g, pos)
				"mine": WorldProps.mine(g, pos)
				"sawmill": WorldProps.sawmill(g, pos)
				"oasis":
					g.blob(pos + Vector3(0, 0.2, 0), Vector3(30, 0.3, 22), Pal.WATER_SHALLOW, 8, 3)
					for i in 5:
						var old := g.xf
						g.set_xform(Transform3D(Basis(Vector3.UP, i), pos + Vector3(cos(i * 1.3) * 34, 0, sin(i * 1.3) * 28)))
						WorldProps.tree(g, "palm")
						g.set_xform(old)
		if g.vertex_count() > 0:
			var mi := MeshInstance3D.new()
			mi.mesh = g.commit()
			add_child(mi)


func _add_windsock(pos: Vector3) -> void:
	var pole := MeshInstance3D.new()
	var g := MeshGen.new()
	g.box(Vector3(0, 3.5, 0), Vector3(0.2, 7.0, 0.2), Pal.CREAM)
	pole.mesh = g.commit()
	pole.position = pos
	add_child(pole)
	var sock := MeshInstance3D.new()
	sock.mesh = WorldProps.windsock_mesh()
	sock.position = pos + Vector3(0, 6.8, 0)
	add_child(sock)
	_windsocks.append(sock)


func _build_clouds() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4242
	var count: int = {"low": 40, "mid": 80, "high": 120}[Settings.quality]
	for v in 5:
		var mm := MultiMesh.new()
		mm.transform_format = MultiMesh.TRANSFORM_3D
		mm.mesh = WorldProps.cloud_mesh(v * 31 + 5)
		var n: int = count / 5
		mm.instance_count = n
		for i in n:
			var p := Vector3(rng.randf_range(-11000, 11000), rng.randf_range(480, 1100), rng.randf_range(-11000, 11000))
			mm.set_instance_transform(i, Transform3D(Basis(Vector3.UP, rng.randf() * TAU).scaled(Vector3.ONE * rng.randf_range(0.8, 1.8)), p))
		var mmi := MultiMeshInstance3D.new()
		mmi.multimesh = mm
		mmi.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(mmi)


func _build_balloons() -> void:
	var cols := [Pal.CORAL, Pal.TURQUOISE, Color("f2c14e"), Color("9b7fd1")]
	var i := 0
	for d in DB.discoveries:
		if d.type != "balloon":
			continue
		var mi := MeshInstance3D.new()
		mi.mesh = WorldProps.balloon_mesh(cols[i % cols.size()])
		mi.position = Vector3(d.pos[0], d.pos[1], d.pos[2])
		mi.visible = not GameState.discovered.has(d.id)
		add_child(mi)
		_balloons[d.id] = mi
		i += 1


func hide_balloon(id: String) -> void:
	if _balloons.has(id):
		(_balloons[id] as Node3D).visible = false


func _build_rain() -> void:
	_rain = CPUParticles3D.new()
	_rain.amount = 500 if Settings.quality != "low" else 220
	_rain.lifetime = 1.2
	_rain.emission_shape = CPUParticles3D.EMISSION_SHAPE_BOX
	_rain.emission_box_extents = Vector3(60, 5, 60)
	_rain.direction = Vector3(0, -1, 0)
	_rain.spread = 4.0
	_rain.initial_velocity_min = 38.0
	_rain.initial_velocity_max = 45.0
	_rain.gravity = Vector3(0, -9.8, 0)
	_rain.local_coords = false
	var qm := QuadMesh.new()
	qm.size = Vector2(0.05, 1.4)
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = Color(0.85, 0.92, 1.0, 0.5)
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.billboard_mode = BaseMaterial3D.BILLBOARD_FIXED_Y
	qm.material = m
	_rain.mesh = qm
	_rain.emitting = false
	add_child(_rain)


# ============================================================ weather & daylight
func generate_weather() -> void:
	weather_zones.clear()
	var rng := RandomNumberGenerator.new()
	rng.seed = GameState.weather_seed * 31 + GameState.day
	var a := rng.randf() * TAU
	global_wind = Vector3(cos(a), 0, sin(a)) * rng.randf_range(1.5, 4.0)
	if GameState.creative_weather == "clear":
		global_wind *= 0.4
		return
	var types := ["rain", "fog", "wind"]
	var n := rng.randi_range(2, 4)
	for i in n:
		var t: String = types[rng.randi() % types.size()]
		if GameState.creative_weather != "" and GameState.creative_weather != "auto":
			t = GameState.creative_weather
		var pos := Vector2(rng.randf_range(-7000, 7000), rng.randf_range(-7000, 7000))
		if GameState.day <= 2 and pos.length() < 2500.0:
			continue
		var d := rng.randf() * TAU
		weather_zones.append({"type": t, "pos": pos, "radius": rng.randf_range(900, 1700), "dir": Vector2(cos(d), sin(d)), "strength": rng.randf_range(7, 13)})
	if GameState.creative_weather in ["rain", "fog", "wind"]:
		weather_zones.append({"type": GameState.creative_weather, "pos": Vector2(focus.x, focus.z), "radius": 6000.0, "dir": Vector2(1, 0), "strength": 9.0})


func zone_at(p: Vector3) -> String:
	for z in weather_zones:
		if Vector2(p.x, p.z).distance_to(z.pos) < z.radius:
			return z.type
	return ""


func storm_at(p: Vector3) -> Dictionary:
	for isl in DB.islands.values():
		if GameState.islands_unlocked.has(isl.id):
			continue
		var c: Array = isl.center
		var d := Vector2(p.x - c[0], p.z - c[1]).length() / float(isl.radius)
		if d < 1.6:
			return isl
	return {}


func update_daylight() -> void:
	var t := GameState.time_of_day
	if GameState.creative_time >= 0.0:
		t = GameState.creative_time
	var day_f := clampf(sin((t - 6.0) / 12.0 * PI), -1.0, 1.0)     # 1 at noon, <0 at night
	var elev := day_f * 70.0
	var az := (t / 24.0) * 360.0 + 90.0
	sun.rotation_degrees = Vector3(-maxf(elev, 6.0), az, 0)
	# below the horizon the light stays as a faint moon glow, but no dark disc in the sky
	sun.sky_mode = DirectionalLight3D.SKY_MODE_LIGHT_AND_SKY if day_f > 0.08 else DirectionalLight3D.SKY_MODE_LIGHT_ONLY
	var light := clampf(day_f * 1.6 + 0.15, 0.06, 1.0)
	var dusk := clampf(1.0 - absf(day_f) * 3.0, 0.0, 1.0)
	sun.light_energy = light * 0.06
	sun.light_color = Color("fff1d6").lerp(Color("ffb77a"), dusk)
	var top := Color("6fc3d6").lerp(Color("1b2a4a"), 1.0 - light)
	var hor := Color("d9f0ec").lerp(Color("ffc69a"), dusk * 0.8).lerp(Color("2c3b5c"), clampf(-day_f * 2.0, 0.0, 1.0))
	sky_mat.sky_top_color = top
	sky_mat.sky_horizon_color = hor
	sky_mat.ground_horizon_color = hor
	env.ambient_light_energy = 0.3 + light * 0.4
	env.fog_light_color = hor.lerp(Color("cfe9ec"), 0.3 * light)
	var fog := _base_fog
	var zone := zone_at(focus)
	if zone == "fog":
		fog *= 7.0
	elif zone == "rain":
		fog *= 2.5
	_in_storm = not storm_at(focus).is_empty()
	if _in_storm:
		fog *= 5.0
		env.fog_light_color = Color("5a6670")
	_fx_fog = lerpf(_fx_fog, fog, 0.05)
	env.fog_density = _fx_fog
	_rain.emitting = zone == "rain" or _in_storm
	_rain.global_position = focus + Vector3(0, 35, 0)


func _process(delta: float) -> void:
	for s in _windsocks:
		var w := wind_at((s as Node3D).global_position)
		if w.length() > 0.3:
			var target := atan2(w.x, w.z)
			(s as Node3D).rotation.y = lerp_angle((s as Node3D).rotation.y, target, delta * 2.0)
			(s as Node3D).rotation.x = lerpf((s as Node3D).rotation.x, -clampf(w.length() / 10.0, 0.1, 1.0) * PI * 0.5 + PI * 0.5, delta)
	var tt := Time.get_ticks_msec() / 1000.0
	for id in _balloons:
		var b: Node3D = _balloons[id]
		if b.visible:
			b.position.y += sin(tt + b.position.x) * delta * 0.4


# ============================================================ mission markers
func clear_markers() -> void:
	for c in _markers.get_children():
		c.queue_free()


func add_marker(pos: Vector3, radius: float, kind: String) -> void:
	var mi := MeshInstance3D.new()
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	match kind:
		"weather":
			var cyl := CylinderMesh.new()
			cyl.top_radius = radius
			cyl.bottom_radius = radius
			cyl.height = 70.0
			cyl.cap_top = false
			cyl.cap_bottom = false
			mi.mesh = cyl
			m.albedo_color = Color(0.5, 0.85, 1.0, 0.22)
			mi.position = pos
		"fire":
			var g := MeshGen.new()
			for i in 6:
				var a := TAU * i / 6.0
				g.cylinder(0.0, 10.0 + i * 2.0, 4.0, 0.5, 5, Pal.EMBER if i % 2 == 0 else Pal.CORAL, cos(a) * 12.0, sin(a) * 12.0)
			mi.mesh = g.commit()
			mi.rotation = Vector3(-PI * 0.5, 0, 0)
			m.albedo_color = Color(1, 1, 1, 0.9)
			m.vertex_color_use_as_albedo = true
			m.vertex_color_is_srgb = true
			var h := terrain.height(pos.x, pos.z)
			mi.position = Vector3(pos.x, h, pos.z)
			var smoke := CPUParticles3D.new()
			smoke.amount = 40
			smoke.lifetime = 6.0
			smoke.direction = Vector3.UP
			smoke.initial_velocity_min = 6.0
			smoke.initial_velocity_max = 10.0
			smoke.gravity = Vector3(0, 1.0, 0)
			smoke.scale_amount_min = 6.0
			smoke.scale_amount_max = 14.0
			smoke.emission_shape = CPUParticles3D.EMISSION_SHAPE_SPHERE
			smoke.emission_sphere_radius = 14.0
			var sm := SphereMesh.new()
			sm.radius = 1.0
			sm.height = 2.0
			sm.radial_segments = 6
			sm.rings = 3
			var smm := StandardMaterial3D.new()
			smm.albedo_color = Color(0.35, 0.33, 0.33, 0.45)
			smm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			smm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			sm.material = smm
			smoke.mesh = sm
			smoke.position = Vector3(pos.x, h + 8.0, pos.z)
			_markers.add_child(smoke)
			var ring := MeshInstance3D.new()
			var tor := TorusMesh.new()
			tor.inner_radius = radius - 3.0
			tor.outer_radius = radius
			ring.mesh = tor
			var rm := StandardMaterial3D.new()
			rm.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
			rm.albedo_color = Color(1, 0.85, 0.3, 0.8)
			rm.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
			ring.material_override = rm
			ring.position = Vector3(pos.x, h + 2.0, pos.z)
			_markers.add_child(ring)
		"waypoint":
			var col := CylinderMesh.new()
			col.top_radius = 4.0
			col.bottom_radius = 4.0
			col.height = 600.0
			col.radial_segments = 8
			col.cap_top = false
			col.cap_bottom = false
			mi.mesh = col
			m.albedo_color = Color(1.0, 0.75, 0.25, 0.45)
			mi.position = Vector3(pos.x, maxf(terrain.height(pos.x, pos.z), 0.0) + 300.0, pos.z)
		"target":
			var tor2 := TorusMesh.new()
			tor2.inner_radius = radius * 0.8
			tor2.outer_radius = radius
			mi.mesh = tor2
			m.albedo_color = Color(1, 0.85, 0.3, 0.7)
			mi.position = pos
	mi.material_override = m
	_markers.add_child(mi)
