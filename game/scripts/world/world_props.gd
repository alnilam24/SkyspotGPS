class_name WorldProps
## Builders for buildings, trees, clouds and runway markings (all procedural, low poly).


static func house(g: MeshGen, pos: Vector3, rot: float, wall: Color, roof: Color, size := Vector3(8, 5, 10)) -> void:
	var old := g.xf
	g.set_xform(old * Transform3D(Basis(Vector3.UP, rot), pos))
	g.box(Vector3(0, size.y * 0.5 - 1.5, 0), Vector3(size.x, size.y + 3.0, size.z), wall)
	_gable(g, Vector3(0, size.y, 0), size.x + 0.8, size.y * 0.55, size.z + 0.8, roof)
	g.box(Vector3(0, 1.1, size.z * 0.5 + 0.02), Vector3(1.2, 2.2, 0.1), Pal.WOOD_DARK, false)
	g.box(Vector3(size.x * 0.25, size.y * 0.55, size.z * 0.5 + 0.02), Vector3(1.2, 1.1, 0.1), Pal.GLASS, false)
	g.set_xform(old)


static func _gable(g: MeshGen, base: Vector3, w: float, h: float, l: float, col: Color) -> void:
	var hw := w * 0.5
	var hl := l * 0.5
	var a := base + Vector3(-hw, 0, -hl)
	var b := base + Vector3(hw, 0, -hl)
	var c := base + Vector3(hw, 0, hl)
	var d := base + Vector3(-hw, 0, hl)
	var ta := base + Vector3(0, h, -hl)
	var tb := base + Vector3(0, h, hl)
	g.quad(b, ta, tb, c, col)
	g.quad(ta, a, d, tb, col.darkened(0.12))
	g.tri(a, ta, b, col.darkened(0.05))
	g.tri(c, tb, d, col.darkened(0.05))


static func hangar(g: MeshGen, pos: Vector3, rot: float) -> void:
	var old := g.xf
	g.set_xform(old * Transform3D(Basis(Vector3.UP, rot), pos))
	g.box(Vector3(0, 2.0, 0), Vector3(34, 8, 26), Pal.SAND)
	# arched roof from rings
	var rings: Array = []
	for z in [-13.5, 13.5]:
		var r: Array = []
		for i in 9:
			var a := PI * float(i) / 8.0
			r.append(Vector3(cos(a) * 17.5, 6.0 + sin(a) * 7.0, z))
		rings.append(r)
	for i in 8:
		g.quad(rings[0][i], rings[0][i + 1], rings[1][i + 1], rings[1][i], Pal.CORAL if i % 2 == 0 else Pal.CORAL_DARK)
	for zi in 2:
		var z := -13.5 if zi == 0 else 13.5
		for i in 8:
			if zi == 0:
				g.tri(Vector3(0, 6, z), rings[0][i + 1], rings[0][i], Pal.SAND_LIGHT)
			else:
				g.tri(Vector3(0, 6, z), rings[1][i], rings[1][i + 1], Pal.SAND_LIGHT)
	g.box(Vector3(0, 4.0, -13.1), Vector3(24, 8, 0.4), Pal.SLATE)   # big door
	g.box(Vector3(0, 9.5, -13.3), Vector3(14, 1.6, 0.2), Pal.CREAM, false)
	g.set_xform(old)


static func tower(g: MeshGen, pos: Vector3) -> void:
	var old := g.xf
	g.set_xform(old * Transform3D(Basis.IDENTITY, pos))
	g.box(Vector3(0, 5, 0), Vector3(4, 14, 4), Pal.CREAM)
	g.box(Vector3(0, 13, 0), Vector3(6, 3, 6), Pal.GLASS)
	g.box(Vector3(0, 14.8, 0), Vector3(7, 0.6, 7), Pal.CORAL)
	g.set_xform(old)


static func fuel_tank(g: MeshGen, pos: Vector3) -> void:
	var old := g.xf
	g.set_xform(old * Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), pos))
	g.cylinder(-2.0, 6.0, 3.0, 3.0, 10, Pal.CREAM)
	g.cylinder(6.0, 6.8, 3.0, 1.0, 10, Pal.CORAL)
	g.set_xform(old)
	g.box(pos + Vector3(4.5, 1.2, 0), Vector3(1.2, 2.4, 1.2), Pal.CORAL)


static func board(g: MeshGen, pos: Vector3, rot: float) -> void:
	var old := g.xf
	g.set_xform(old * Transform3D(Basis(Vector3.UP, rot), pos))
	g.box(Vector3(-1.6, 1.5, 0), Vector3(0.25, 3.0, 0.25), Pal.WOOD_DARK)
	g.box(Vector3(1.6, 1.5, 0), Vector3(0.25, 3.0, 0.25), Pal.WOOD_DARK)
	g.box(Vector3(0, 2.6, 0), Vector3(3.8, 2.0, 0.2), Pal.WOOD)
	for i in 3:
		g.box(Vector3(-1.0 + i * 1.0, 2.6, 0.12), Vector3(0.7, 0.9, 0.04), Pal.CREAM, false)
	g.set_xform(old)


static func tree(g: MeshGen, kind: String) -> void:
	match kind:
		"conifer":
			g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			g.cylinder(-0.5, 2.0, 0.35, 0.3, 5, Pal.WOOD_DARK)
			g.cylinder(1.5, 7.0, 2.6, 0.2, 6, Pal.MOSS_DARK)
			g.cylinder(4.5, 10.0, 1.9, 0.05, 6, Pal.MOSS_DARK.lightened(0.08))
			g.set_xform(Transform3D.IDENTITY)
		"snowpine":
			g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			g.cylinder(-0.5, 2.0, 0.35, 0.3, 5, Pal.WOOD_DARK)
			g.cylinder(1.5, 7.0, 2.4, 0.2, 6, Pal.MOSS_DARK.darkened(0.15))
			g.cylinder(5.0, 9.0, 1.5, 0.05, 6, Pal.SNOW)
			g.set_xform(Transform3D.IDENTITY)
		"round":
			g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			g.cylinder(-0.5, 3.0, 0.4, 0.3, 5, Pal.WOOD)
			g.set_xform(Transform3D.IDENTITY)
			g.blob(Vector3(0, 5.0, 0), Vector3(3.0, 2.6, 3.0), Pal.MOSS, 6, 4)
		"cactus":
			g.box(Vector3(0, 2.0, 0), Vector3(0.7, 4.0, 0.7), Pal.MOSS)
			g.box(Vector3(0.8, 2.6, 0), Vector3(0.9, 0.5, 0.5), Pal.MOSS)
			g.box(Vector3(1.05, 3.3, 0), Vector3(0.45, 1.4, 0.45), Pal.MOSS)
		"palm":
			g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), Vector3.ZERO))
			g.cylinder(-0.5, 7.0, 0.35, 0.25, 5, Pal.WOOD)
			g.set_xform(Transform3D.IDENTITY)
			for i in 5:
				var a := TAU * i / 5.0
				var d := Vector3(cos(a), 0, sin(a))
				g.quad(Vector3(0, 7.2, 0), Vector3(0, 7.2, 0) + d * 3.5 + Vector3(0, -1.2, 0) + d.cross(Vector3.UP) * 0.6,
					Vector3(0, 7.2, 0) + d * 3.5 + Vector3(0, -1.2, 0) - d.cross(Vector3.UP) * 0.6, Vector3(0, 7.2, 0), Pal.MOSS)
		"rock":
			g.blob(Vector3(0, 0.6, 0), Vector3(2.2, 1.6, 1.8), Pal.STONE, 5, 3)


static func tree_mesh(kind: String) -> ArrayMesh:
	var g := MeshGen.new()
	tree(g, kind)
	return g.commit()


static func cloud_mesh(seed: int) -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = seed
	var g := MeshGen.new()
	var n := rng.randi_range(4, 7)
	for i in n:
		var c := Vector3(rng.randf_range(-40, 40), rng.randf_range(-6, 10), rng.randf_range(-25, 25))
		var r := rng.randf_range(16, 32)
		g.blob(c, Vector3(r, r * 0.6, r * 0.8), Pal.CREAM.lerp(Color.WHITE, 0.5), 7, 4)
	var m := g.commit()
	var mat := StandardMaterial3D.new()
	mat.vertex_color_use_as_albedo = true
	mat.vertex_color_is_srgb = true
	mat.roughness = 1.0
	mat.emission_enabled = true
	mat.emission = Color(0.55, 0.55, 0.58)
	m.surface_set_material(0, mat)
	return m


## Runway surface with markings, in world space.
static func runway(g: MeshGen, ap: Dictionary) -> void:
	var p: Array = ap.pos
	var y := float(ap.elev) + 0.08
	var dir := Terrain.runway_dir(ap)
	var side := Vector3(-dir.z, 0, dir.x)
	var c := Vector3(p[0], y, p[1])
	var hl := float(ap.length) * 0.5
	var hw := float(ap.width) * 0.5
	var surf: String = ap.surface
	if surf == "water":
		# buoys along the edges
		for i in 9:
			var u := -hl + float(ap.length) * i / 8.0
			for s in [-1.0, 1.0]:
				var b: Vector3 = c + dir * u + side * hw * s
				b.y = 0.2
				g.blob(b, Vector3(0.8, 0.7, 0.8), Pal.CORAL if i % 2 == 0 else Pal.CREAM, 6, 3)
		return
	var col: Color
	match surf:
		"asphalt": col = Color("6b7378")
		"dirt": col = Color("b99a6b")
		"snow": col = Color("eef4f7")
		_: col = Color("8fbf62")
	_strip(g, c, dir, side, hl, hw, col)
	var mark := Color.WHITE if surf != "snow" else Pal.CORAL
	if surf == "asphalt":
		var n := int(float(ap.length) / 40.0)
		for i in n:
			var u := -hl + 30.0 + i * 40.0
			if u > hl - 30.0:
				break
			_strip(g, c + dir * u + Vector3(0, 0.03, 0), dir, side, 7.0, 0.5, mark)
		for s in [-1.0, 1.0]:
			for k in 4:
				_strip(g, c + dir * (s * (hl - 12.0)) + side * (-hw + 4.0 + k * (hw * 2.0 - 8.0) / 3.0) + Vector3(0, 0.03, 0), dir, side, 8.0, 0.8, mark)
	else:
		# corner markers
		for su in [-1.0, 1.0]:
			for sv in [-1.0, 1.0]:
				var m: Vector3 = c + dir * (su * (hl - 3.0)) + side * (sv * (hw + 1.0))
				g.box(m + Vector3(0, 0.4, 0), Vector3(1.2, 0.8, 1.2), mark)
		for i in 6:
			var u2 := -hl + float(ap.length) * (i + 0.5) / 6.0
			for sv2 in [-1.0, 1.0]:
				g.box(c + dir * u2 + side * (sv2 * (hw + 1.0)) + Vector3(0, 0.3, 0), Vector3(0.6, 0.6, 0.6), mark)


static func _strip(g: MeshGen, c: Vector3, dir: Vector3, side: Vector3, hl: float, hw: float, col: Color) -> void:
	var a := c - dir * hl - side * hw
	var b := c + dir * hl - side * hw
	var d := c - dir * hl + side * hw
	var e := c + dir * hl + side * hw
	g.quad(a, d, e, b, col)
	g.quad(a, b, e, d, col)


static func lighthouse(g: MeshGen, pos: Vector3) -> void:
	for i in 6:
		var y0 := i * 4.0
		var old := g.xf
		g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), pos))
		g.cylinder(y0, y0 + 4.0, 3.2 - i * 0.25, 3.2 - (i + 1) * 0.25, 10, Pal.CORAL if i % 2 == 0 else Pal.CREAM)
		g.set_xform(old)
	g.box(pos + Vector3(0, 25.5, 0), Vector3(3.2, 3.0, 3.2), Pal.GLASS)
	g.box(pos + Vector3(0, 27.4, 0), Vector3(4.0, 0.8, 4.0), Pal.INK)


static func platform(g: MeshGen, pos: Vector3) -> void:
	for x in [-14.0, 14.0]:
		for z in [-14.0, 14.0]:
			g.box(pos + Vector3(x, 6.0, z), Vector3(2.2, 40.0, 2.2), Pal.SLATE)
	g.box(pos + Vector3(0, 24.0, 0), Vector3(40, 2.5, 40), Pal.DARK_METAL)
	g.box(pos + Vector3(-8, 29.0, -8), Vector3(12, 8, 12), Pal.CORAL)
	g.box(pos + Vector3(10, 27.5, 8), Vector3(10, 5, 14), Pal.CREAM)
	g.box(pos + Vector3(12, 40.0, -12), Vector3(1.5, 30, 1.5), Pal.SLATE)
	g.box(pos + Vector3(0, 25.4, 0), Vector3(14, 0.2, 14), Pal.TURQUOISE)
	g.box(pos + Vector3(0, 2.0, -22), Vector3(10, 1.0, 6), Pal.WOOD)   # boat dock


static func station(g: MeshGen, pos: Vector3) -> void:
	g.blob(pos + Vector3(0, 3, 0), Vector3(12, 9, 12), Pal.CREAM, 8, 4)
	g.blob(pos + Vector3(22, 2, 6), Vector3(8, 6, 8), Pal.TURQUOISE, 8, 4)
	g.box(pos + Vector3(10, 2.5, 3), Vector3(14, 4, 4), Pal.SAND)
	g.box(pos + Vector3(-14, 12, -6), Vector3(1, 26, 1), Pal.METAL)
	g.blob(pos + Vector3(-14, 25, -6), Vector3(3, 1.2, 3), Pal.CORAL, 6, 3)


static func weather_station(g: MeshGen, pos: Vector3) -> void:
	g.box(pos + Vector3(0, 2.5, 0), Vector3(8, 5, 6), Pal.CORAL)
	g.box(pos + Vector3(6, 9, 0), Vector3(0.6, 18, 0.6), Pal.METAL)
	g.blob(pos + Vector3(-5, 6.5, 0), Vector3(2.5, 2.5, 2.5), Pal.CREAM, 8, 4)
	for i in 3:
		g.box(pos + Vector3(6 + cos(TAU * i / 3.0) * 1.2, 17.5, sin(TAU * i / 3.0) * 1.2), Vector3(0.6, 0.6, 0.6), Pal.TURQUOISE)


static func mine(g: MeshGen, pos: Vector3) -> void:
	g.box(pos + Vector3(0, 4, 0), Vector3(16, 10, 12), Pal.STONE.darkened(0.2))
	g.box(pos + Vector3(0, 10, 0), Vector3(4, 12, 4), Pal.SLATE)
	g.box(pos + Vector3(14, 3, 0), Vector3(20, 1, 2), Pal.WOOD_DARK)
	g.blob(pos + Vector3(-16, 2, 6), Vector3(7, 4, 6), Color("8a6a50"), 6, 3)
	g.blob(pos + Vector3(-12, 1.5, -8), Vector3(5, 3, 5), Color("a07b5a"), 6, 3)


static func mill(g: MeshGen, pos: Vector3) -> void:
	var old := g.xf
	g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), pos))
	g.cylinder(-2.0, 14.0, 4.0, 2.6, 8, Pal.CREAM)
	g.cylinder(14.0, 17.0, 3.0, 0.3, 8, Pal.CORAL)
	g.set_xform(old)
	for i in 4:
		var a := TAU * i / 4.0 + 0.3
		var d := Vector3(cos(a), sin(a), 0)
		g.quad(pos + Vector3(0, 13, -3.2) + d.cross(Vector3.BACK) * 0.6, pos + Vector3(0, 13, -3.2) + d * 9.0 + d.cross(Vector3.BACK) * 1.0,
			pos + Vector3(0, 13, -3.2) + d * 9.0 - d.cross(Vector3.BACK) * 1.0, pos + Vector3(0, 13, -3.2) - d.cross(Vector3.BACK) * 0.6, Pal.WOOD)


static func pier(g: MeshGen, pos: Vector3) -> void:
	g.box(pos + Vector3(0, 1.2, 0), Vector3(4, 0.4, 70), Pal.WOOD)
	for i in 8:
		g.box(pos + Vector3(-1.8, -1, -34 + i * 9.5), Vector3(0.4, 5, 0.4), Pal.WOOD_DARK)
		g.box(pos + Vector3(1.8, -1, -34 + i * 9.5), Vector3(0.4, 5, 0.4), Pal.WOOD_DARK)
	for b in 3:
		g.box(pos + Vector3(7 + b * 2, 0.4, -20 + b * 15), Vector3(3, 1.2, 7), [Pal.CORAL, Pal.TURQUOISE, Pal.SAND][b])


static func sawmill(g: MeshGen, pos: Vector3) -> void:
	house(g, pos, 0.4, Pal.WOOD, Pal.SLATE, Vector3(14, 6, 10))
	for i in 5:
		var old := g.xf
		g.set_xform(Transform3D(Basis(Vector3.UP, PI * 0.5), pos + Vector3(14, 0.8 + (i % 2) * 1.4, -6 + i * 1.4)))
		g.cylinder(-6.0, 6.0, 0.7, 0.7, 6, Pal.WOOD)
		g.set_xform(old)


static func barn(g: MeshGen, pos: Vector3, rot: float) -> void:
	house(g, pos, rot, Pal.CORAL_DARK, Pal.SLATE, Vector3(12, 7, 16))
	var old := g.xf
	g.set_xform(Transform3D(Basis(Vector3.RIGHT, -PI * 0.5), pos + Vector3(11, 0, 0)))
	g.cylinder(-1.0, 12.0, 2.5, 2.5, 8, Pal.CREAM)
	g.cylinder(12.0, 14.0, 2.5, 0.3, 8, Pal.SLATE)
	g.set_xform(old)


static func balloon_mesh(col: Color) -> ArrayMesh:
	var g := MeshGen.new()
	g.blob(Vector3(0, 6, 0), Vector3(5, 6, 5), col, 8, 5)
	g.box(Vector3(0, -2.5, 0), Vector3(1.6, 1.3, 1.6), Pal.WOOD)
	for s in [Vector3(0.7, 0, 0.7), Vector3(-0.7, 0, 0.7), Vector3(0.7, 0, -0.7), Vector3(-0.7, 0, -0.7)]:
		g.box(s + Vector3(0, -0.5, 0), Vector3(0.06, 3.0, 0.06), Pal.INK, false)
	return g.commit()


static func windsock_mesh() -> ArrayMesh:
	var g := MeshGen.new()
	g.set_xform(Transform3D(Basis.IDENTITY, Vector3.ZERO))
	g.cylinder(0.0, 3.0, 0.5, 0.25, 6, Pal.CORAL)
	g.cylinder(1.0, 2.0, 0.42, 0.34, 6, Pal.CREAM)
	return g.commit()
