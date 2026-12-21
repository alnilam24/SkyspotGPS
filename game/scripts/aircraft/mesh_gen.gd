class_name MeshGen
extends RefCounted
## Procedural meshes (vertex coloured). World objects are flat-shaded low-poly; aircraft parts are
## built with more detail and smooth normals (`smooth_group`). No imported models.

var st := SurfaceTool.new()
var xf := Transform3D.IDENTITY
var flip := false
var _count := 0
var smooth_group := -1          # >= 0: triangles share averaged normals inside this group
var _next_group := 0
var _used_smooth := false

## Aircraft parts are built with finer rings (set while add_part runs).
static var detail := 1

static var _mat: StandardMaterial3D
static var _outline_mat: ShaderMaterial


func _init() -> void:
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_smooth_group(-1)


static func material() -> StandardMaterial3D:
	if _mat == null:
		_mat = StandardMaterial3D.new()
		_mat.vertex_color_use_as_albedo = true
		_mat.vertex_color_is_srgb = true
		_mat.roughness = 0.62
		_mat.metallic_specular = 0.35
	return _mat


static func outline_material() -> ShaderMaterial:
	if _outline_mat == null:
		_outline_mat = ShaderMaterial.new()
		_outline_mat.shader = load("res://shaders/outline.gdshader")
	return _outline_mat


func set_xform(t: Transform3D) -> void:
	xf = t
	flip = t.basis.determinant() < 0.0


func tri(a: Vector3, b: Vector3, c: Vector3, col: Color) -> void:
	var pa := xf * a
	var pb := xf * b
	var pc := xf * c
	if not flip:
		# primitives are written counter-clockwise from outside; Godot front faces are clockwise
		var tmp := pb
		pb = pc
		pc = tmp
	var n := (pc - pa).cross(pb - pa).normalized()
	st.set_smooth_group(smooth_group if smooth_group >= 0 else 0xFFFFFFFF)
	if smooth_group >= 0:
		_used_smooth = true
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(pa)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(pb)
	st.set_color(col)
	st.set_normal(n)
	st.add_vertex(pc)
	_count += 3


## Start a new smooth surface (only for aircraft detail); returns the previous group.
func begin_smooth() -> int:
	var prev := smooth_group
	if detail > 1:
		smooth_group = _next_group
		_next_group += 1
	return prev


func quad(a: Vector3, b: Vector3, c: Vector3, d: Vector3, col: Color) -> void:
	## Counter-clockwise when seen from outside.
	tri(a, b, c, col)
	tri(a, c, d, col)


func box(center: Vector3, size: Vector3, col: Color, shade := true) -> void:
	var h := size * 0.5
	var p := [
		center + Vector3(-h.x, -h.y, -h.z), center + Vector3(h.x, -h.y, -h.z),
		center + Vector3(h.x, h.y, -h.z), center + Vector3(-h.x, h.y, -h.z),
		center + Vector3(-h.x, -h.y, h.z), center + Vector3(h.x, -h.y, h.z),
		center + Vector3(h.x, h.y, h.z), center + Vector3(-h.x, h.y, h.z)]
	var dark := col.darkened(0.12) if shade else col
	quad(p[4], p[5], p[6], p[7], col)      # +z
	quad(p[1], p[0], p[3], p[2], col)      # -z
	quad(p[5], p[1], p[2], p[6], col)      # +x
	quad(p[0], p[4], p[7], p[3], col)      # -x
	quad(p[3], p[7], p[6], p[2], col.lightened(0.04))  # +y
	quad(p[0], p[1], p[5], p[4], dark)     # -y


## Ring of points (ellipse) in the XY plane at depth z. `rot` turns the polygon.
static func ring(z: float, w: float, h: float, sides: int, rot := 0.0, cx := 0.0, cy := 0.0) -> Array:
	if detail > 1 and sides < 16:
		sides = maxi(sides * detail, 16)
	var r: Array = []
	for i in sides:
		var a := rot + TAU * float(i) / sides
		r.append(Vector3(cx + cos(a) * w * 0.5, cy + sin(a) * h * 0.5, z))
	return r


## Connect rings in order. Rings must have equal point counts and run along +z or -z.
func loft(rings: Array, col: Color, cap_start := true, cap_end := true, cols: Array = []) -> void:
	for k in rings.size() - 1:
		var a: Array = rings[k]
		var b: Array = rings[k + 1]
		var c: Color = cols[k] if k < cols.size() else col
		var n := a.size()
		var prev := begin_smooth()
		for i in n:
			var j := (i + 1) % n
			quad(a[i], a[j], b[j], b[i], c)
		smooth_group = prev
	if cap_start:
		_cap(rings[0], col, true)
	if cap_end:
		_cap(rings[-1], col, false)


func _cap(r: Array, col: Color, reverse: bool) -> void:
	var c := Vector3.ZERO
	for p in r:
		c += p
	c /= r.size()
	for i in r.size():
		var j := (i + 1) % r.size()
		if reverse:
			tri(c, r[j], r[i], col)
		else:
			tri(c, r[i], r[j], col)


## Cylinder / cone along Z from z0 to z1.
func cylinder(z0: float, z1: float, r0: float, r1: float, sides: int, col: Color, cx := 0.0, cy := 0.0) -> void:
	loft([ring(z0, r0 * 2, r0 * 2, sides, 0.0, cx, cy), ring(z1, r1 * 2, r1 * 2, sides, 0.0, cx, cy)], col)


## Cylinder along X (wheels).
func wheel_x(center: Vector3, radius: float, width: float, col: Color, sides := 10) -> void:
	var old := xf
	set_xform(xf * Transform3D(Basis(Vector3.UP, PI * 0.5), center))
	cylinder(-width * 0.5, width * 0.5, radius, radius, sides, col)
	cylinder(-width * 0.5 - 0.01, width * 0.5 + 0.01, radius * 0.45, radius * 0.45, 6, Pal.METAL)
	set_xform(old)


## Low icosphere-ish blob.
func blob(center: Vector3, radius: Vector3, col: Color, sides := 6, stacks := 4) -> void:
	if detail > 1:
		sides = maxi(sides * detail, 16)
		stacks = maxi(stacks * detail, 8)
	var prev := begin_smooth()
	var rings: Array = []
	for s in range(1, stacks):
		var v := PI * float(s) / stacks
		var y := -cos(v)
		var rr := sin(v)
		var rg: Array = []
		for i in sides:
			var a := TAU * float(i) / sides + (0.3 if s % 2 == 0 else 0.0)
			rg.append(center + Vector3(cos(a) * rr * radius.x, y * radius.y, sin(a) * rr * radius.z))
		rings.append(rg)
	var bottom := center + Vector3(0, -radius.y, 0)
	var top := center + Vector3(0, radius.y, 0)
	for i in sides:
		var j := (i + 1) % sides
		tri(bottom, rings[0][i], rings[0][j], col.darkened(0.1) if detail == 1 else col)
		tri(top, rings[-1][j], rings[-1][i], col.lightened(0.05) if detail == 1 else col)
	for k in rings.size() - 1:
		for i in sides:
			var j := (i + 1) % sides
			quad(rings[k][i], rings[k + 1][i], rings[k + 1][j], rings[k][j], col)
	smooth_group = prev


func commit() -> ArrayMesh:
	if _count == 0:
		return ArrayMesh.new()
	if _used_smooth:
		st.generate_normals()
	var m := st.commit()
	m.surface_set_material(0, material())
	return m


func vertex_count() -> int:
	return _count


## Copy of a mesh with averaged (smooth) normals, used for the inverted-hull outline.
static func outline_mesh(mesh: ArrayMesh, width := 0.035) -> ArrayMesh:
	if mesh.get_surface_count() == 0:
		return ArrayMesh.new()
	var arr := mesh.surface_get_arrays(0)
	var verts: PackedVector3Array = arr[Mesh.ARRAY_VERTEX]
	var norms: PackedVector3Array = arr[Mesh.ARRAY_NORMAL]
	var acc := {}
	for i in verts.size():
		var key := verts[i].snapped(Vector3.ONE * 0.001)
		acc[key] = acc.get(key, Vector3.ZERO) + norms[i]
	var out := PackedVector3Array()
	out.resize(verts.size())
	var outn := PackedVector3Array()
	outn.resize(verts.size())
	for i in verts.size():
		var n: Vector3 = acc[verts[i].snapped(Vector3.ONE * 0.001)].normalized()
		outn[i] = n
		out[i] = verts[i] + n * width
	var a2 := []
	a2.resize(Mesh.ARRAY_MAX)
	a2[Mesh.ARRAY_VERTEX] = out
	a2[Mesh.ARRAY_NORMAL] = outn
	var m := ArrayMesh.new()
	m.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, a2)
	m.surface_set_material(0, outline_material())
	return m


# ======================================================================= aircraft parts
static func part_color(p: Dictionary, d: Dictionary) -> Color:
	var c: String = p.get("color", "")
	if c != "":
		return Color(c)
	match d.cat:
		"cockpit": return Pal.CORAL
		"engine": return Pal.DARK_METAL if d.mat != "wood" else Pal.SLATE
		"gear": return Pal.SLATE
		"tank": return Pal.SAND
		"util": return Pal.TURQUOISE
	return Pal.tier_color(d.mat)


## Adds the geometry of one placed part (in aircraft space unless local=true).
## skip_moving: leave out propellers / retractable gear (they get their own nodes in flight).
func add_part(p: Dictionary, local := false, skip_moving := false) -> void:
	var d := DB.part(p.id)
	if d.is_empty():
		return
	set_xform(Transform3D(PartGeo.basis(p), Vector3.ZERO) if local else PartGeo.xform(p))
	var col := part_color(p, d)
	var s := PartGeo.size(p)
	var kind: String = d.mesh.kind
	var old_detail := detail
	detail = 2
	match kind:
		"cockpit": _cockpit(d, s, col)
		"segment": _segment(p, d, s, col)
		"droptank": _droptank(s, col)
		"pod": _pod(s, col, d.has("cargo_vol"))
		"wing": _wing(d.wing, col)
		"prop", "pusher", "inline", "radial", "electric", "turboprop", "jet", "booster":
			_engine(kind, s, col, skip_moving)
		"tailwheel", "wheel", "heavywheel", "ski", "float":
			if not (skip_moving and d.gear.retract):
				_gear(kind, d.gear, s, col)
		"chute", "flaps", "light", "hook", "weather":
			_util(kind, s, col)
		_:
			box(Vector3.ZERO, s, col)
	detail = old_detail


func _cockpit(d: Dictionary, s: Vector3, col: Color) -> void:
	var style: String = d.mesh.style
	var w := s.x
	var h := s.y
	var l := s.z
	var hl := l * 0.5
	var sides := 8
	var rot := PI / 8.0
	match style:
		"jet":
			loft([ring(-hl, w * 0.15, h * 0.12, sides, rot, 0, -h * 0.1), ring(-hl * 0.3, w * 0.8, h * 0.75, sides, rot),
				ring(hl, w, h, sides, rot)], col)
			blob(Vector3(0, h * 0.4, -hl * 0.1), Vector3(w * 0.32, h * 0.35, l * 0.32), Pal.GLASS, 6, 4)
		"freighter":
			loft([ring(-hl, w * 0.7, h * 0.6, sides, rot, 0, -h * 0.1), ring(-hl * 0.5, w * 0.98, h * 0.95, sides, rot), ring(hl, w, h, sides, rot)], col)
			box(Vector3(0, h * 0.18, -hl * 0.72), Vector3(w * 0.75, h * 0.25, l * 0.12), Pal.GLASS, false)
		_:
			var nose_w := 0.7 if style == "open" else 0.62
			loft([ring(-hl, w * nose_w, h * nose_w, sides, rot), ring(hl, w, h, sides, rot)], col)
			if style == "open":
				box(Vector3(0, h * 0.5, -hl * 0.2), Vector3(w * 0.6, 0.05, 0.08), Pal.GLASS, false)
				box(Vector3(0, h * 0.47, hl * 0.1), Vector3(w * 0.55, 0.06, l * 0.4), Pal.INK, false)
			else:
				var gl := l * (0.75 if style == "double" else 0.5)
				blob(Vector3(0, h * 0.45, -hl * 0.05), Vector3(w * 0.38, h * 0.3, gl * 0.5), Pal.GLASS, 6, 4)
			if style == "nose":
				box(Vector3(0, -h * 0.05, -hl * 0.6), Vector3(w * 0.72, h * 0.04, l * 0.25), col.darkened(0.25), false)


func _segment(p: Dictionary, d: Dictionary, s: Vector3, col: Color) -> void:
	var pr := PartGeo.params(p)
	var t := float(pr.taper)
	var rnd := float(pr.round)
	var hl := s.z * 0.5
	var style: String = d.mesh.style
	# rounded-box section: exponent 2 = ellipse … large = nearly square, always smooth
	var ex := lerpf(7.0, 2.0, clampf(rnd, 0.0, 1.0))
	var r0 := _super(-hl, s.x, s.y, ex)
	var r1 := _super(hl, s.x * t, s.y * t, ex)
	if rnd < 0.02:
		# square segments: make the ellipse ring a true box section
		r0 = _square(-hl, s.x, s.y)
		r1 = _square(hl, s.x * t, s.y * t)
	match style:
		"tank":
			loft([r0, r1], col)
			var bands := 2 if s.z > 1.5 else 1
			for b in bands:
				var z := -hl + s.z * float(b + 1) / (bands + 1)
				var k := lerpf(1.0, t, (z + hl) / s.z)
				box(Vector3(0, 0, z), Vector3(s.x * k * 1.02, s.y * k * 1.02, 0.06), Pal.CORAL_DARK, false)
		"battery":
			loft([r0, r1], col)
			box(Vector3(0, s.y * 0.5, 0), Vector3(0.3, 0.06, s.z * 0.6), Pal.MOSS, false)
		"cargo":
			loft([r0, r1], col)
			# loading ramp outline
			box(Vector3(s.x * 0.5 * (1 + t) * 0.5, 0, 0), Vector3(0.04, s.y * 0.7, s.z * 0.55), col.darkened(0.3), false)
			box(Vector3(-s.x * 0.5 * (1 + t) * 0.5, 0, 0), Vector3(0.04, s.y * 0.7, s.z * 0.55), col.darkened(0.3), false)
		"cone":
			loft([r0, r1], col)
		_:
			loft([r0, r1], col)


static func _super(z: float, w: float, h: float, ex: float, n := 28) -> Array:
	var r: Array = []
	for i in n:
		var a := PI / 4.0 + TAU * float(i) / n
		var c := cos(a)
		var sn := sin(a)
		r.append(Vector3(signf(c) * pow(absf(c), 2.0 / ex) * w * 0.5, signf(sn) * pow(absf(sn), 2.0 / ex) * h * 0.5, z))
	return r


static func _square(z: float, w: float, h: float) -> Array:
	return [Vector3(w * 0.5, -h * 0.5, z), Vector3(w * 0.5, h * 0.5, z), Vector3(-w * 0.5, h * 0.5, z), Vector3(-w * 0.5, -h * 0.5, z)]


func _droptank(s: Vector3, col: Color) -> void:
	box(Vector3(0, 0.05, 0), Vector3(0.08, 0.3, 0.5), Pal.SLATE)
	var hl := s.z * 0.5
	loft([ring(-hl, 0.05, 0.05, 6), ring(-hl * 0.6, s.x, s.y, 6), ring(hl * 0.6, s.x, s.y, 6), ring(hl, 0.08, 0.08, 6)], col)


func _pod(s: Vector3, col: Color, cargo: bool) -> void:
	var hl := s.z * 0.5
	var cx := 0.25
	loft([ring(-hl, 0.05, 0.05, 6, 0, cx), ring(-hl * 0.6, s.x, s.y, 6, 0, cx), ring(hl * 0.6, s.x, s.y, 6, 0, cx), ring(hl, 0.05, 0.05, 6, 0, cx)], col)
	if cargo:
		box(Vector3(cx, s.y * 0.5, 0), Vector3(0.2, 0.03, s.z * 0.4), Pal.INK, false)


func _airfoil(chord: float, thick: float, x: float, z_off: float, y_off: float) -> Array:
	## Closed profile: leading edge, upper surface back to the trailing edge, lower surface forward.
	var pts: Array = []
	var n := 9 if detail > 1 else 3
	var le := z_off - chord * 0.5
	pts.append(Vector3(x, y_off, le))
	for k in range(1, n + 1):
		var u := (1.0 - cos(PI * float(k) / (n + 1))) * 0.5
		pts.append(Vector3(x, y_off + thick * 0.5 * _thick(u), le + u * chord))
	pts.append(Vector3(x, y_off, le + chord))
	for k in range(n, 0, -1):
		var u := (1.0 - cos(PI * float(k) / (n + 1))) * 0.5
		pts.append(Vector3(x, y_off - thick * 0.3 * _thick(u), le + u * chord))
	return pts


## Normalised airfoil thickness (1.0 at 30 % chord).
static func _thick(u: float) -> float:
	return maxf((0.2969 * sqrt(u) - 0.126 * u - 0.3516 * u * u + 0.2843 * u * u * u - 0.1036 * u * u * u * u) / 0.1, 0.0)


func _wing(w: Dictionary, col: Color) -> void:
	var span := float(w.span)
	var chord := float(w.chord)
	var tip := chord * float(w.taper)
	var th := float(w.thick)
	var sweep := tan(deg_to_rad(float(w.sweep))) * span
	var old := xf
	var frame := Transform3D.IDENTITY
	if w.axis == "y":
		frame = Transform3D(Basis(Vector3(0, 0, 1), PI * 0.5), Vector3.ZERO)
	elif float(w.dihedral) != 0.0:
		frame = Transform3D(Basis(Vector3(0, 0, 1), deg_to_rad(float(w.dihedral))), Vector3.ZERO)
	set_xform(old * frame)
	var layers := [0.0]
	if w.biplane:
		layers = [0.0, 1.2]
	for y in layers:
		# root sits on the attach point, tip trails back by the sweep
		var root := _airfoil(chord, th, 0.0, 0.0, y)
		var tipr := _airfoil(tip, th * 0.7, span, sweep + (chord - tip) * 0.25, y)
		# loft along +x: flip ring order so faces point outwards
		_loft_x(root, tipr, col)
		# control surface strip (aileron / elevator / rudder) in a darker shade
		var cs := chord * 0.22
		box(Vector3(span * 0.6, y, (sweep * 0.6) + chord * 0.5 - cs * 0.5 - (chord - tip) * 0.15), Vector3(span * 0.5, th * 0.35, cs), col.darkened(0.18), false)
	if w.biplane:
		for x in [span * 0.25, span * 0.8]:
			box(Vector3(x, 0.6, 0), Vector3(0.06, 1.2, 0.08), Pal.WOOD_DARK, false)
	set_xform(old)


func _loft_x(a: Array, b: Array, col: Color) -> void:
	var n := a.size()
	var prev := begin_smooth()
	for i in n:
		var j := (i + 1) % n
		quad(a[i], a[j], b[j], b[i], col)
	smooth_group = prev
	_cap(a, col, true)
	_cap(b, col, false)


func _engine(kind: String, s: Vector3, col: Color, skip_moving: bool) -> void:
	var hl := s.z * 0.5
	match kind:
		"prop":
			loft([ring(-hl, s.x * 0.55, s.y * 0.55, 8), ring(-hl * 0.2, s.x, s.y, 8), ring(hl, s.x, s.y, 8)], col)
			cylinder(-hl - 0.25, -hl, 0.05, 0.2, 6, Pal.CREAM)
			if not skip_moving:
				prop_blades(Vector3(0, 0, -hl - 0.12), 0.95, Pal.WOOD, 2)
		"pusher":
			loft([ring(-hl, s.x, s.y, 8), ring(hl * 0.2, s.x, s.y, 8), ring(hl, s.x * 0.55, s.y * 0.55, 8)], col)
			cylinder(hl, hl + 0.25, 0.2, 0.05, 6, Pal.CREAM)
			if not skip_moving:
				prop_blades(Vector3(0, 0, hl + 0.12), 0.95, Pal.WOOD, 2)
		"inline":
			loft([ring(-hl, s.x * 0.45, s.y * 0.45, 8), ring(-hl * 0.3, s.x * 0.92, s.y * 0.92, 8), ring(hl, s.x, s.y, 8)], col)
			cylinder(-hl - 0.3, -hl, 0.05, 0.22, 6, Pal.CREAM)
			if not skip_moving:
				prop_blades(Vector3(0, 0, -hl - 0.15), 1.0, Pal.INK, 2)
		"radial":
			loft([ring(-hl, s.x, s.y, 10), ring(hl * 0.3, s.x * 0.9, s.y * 0.9, 10), ring(hl, s.x * 0.6, s.y * 0.6, 10)], col)
			for i in 7:
				var a := TAU * i / 7.0
				box(Vector3(cos(a) * s.x * 0.33, sin(a) * s.y * 0.33, -hl + 0.02), Vector3(0.16, 0.16, 0.1), Pal.METAL)
			cylinder(-hl - 0.35, -hl, 0.06, 0.25, 6, Pal.CORAL)
			if not skip_moving:
				prop_blades(Vector3(0, 0, -hl - 0.18), 1.4, Pal.INK, 3)
		"electric":
			loft([ring(-hl, s.x * 0.6, s.y * 0.6, 8), ring(hl, s.x, s.y, 8)], col)
			box(Vector3(0, s.y * 0.5, 0), Vector3(0.12, 0.04, s.z * 0.6), Pal.TURQUOISE, false)
			cylinder(-hl - 0.2, -hl, 0.04, 0.15, 6, Pal.CREAM)
			if not skip_moving:
				prop_blades(Vector3(0, 0, -hl - 0.1), 0.8, Pal.CREAM, 3)
		"turboprop":
			loft([ring(-hl, s.x * 0.7, s.y * 0.7, 8), ring(-hl * 0.5, s.x, s.y, 8), ring(hl * 0.6, s.x * 0.9, s.y * 0.9, 8), ring(hl, s.x * 0.5, s.y * 0.5, 8)], col)
			cylinder(hl - 0.05, hl + 0.15, 0.18, 0.15, 6, Pal.INK)
			cylinder(-hl - 0.3, -hl, 0.05, 0.25, 6, Pal.METAL)
			if not skip_moving:
				prop_blades(Vector3(0, 0, -hl - 0.15), 1.25, Pal.INK, 4)
		"jet":
			loft([ring(-hl, s.x * 0.9, s.y * 0.9, 10), ring(-hl * 0.7, s.x, s.y, 10), ring(hl * 0.6, s.x * 0.95, s.y * 0.95, 10), ring(hl, s.x * 0.7, s.y * 0.7, 10)], col)
			cylinder(-hl + 0.01, -hl + 0.02, s.x * 0.4, s.x * 0.4, 10, Pal.INK)
			cylinder(hl - 0.02, hl - 0.01, s.x * 0.3, s.x * 0.3, 10, Pal.EMBER.darkened(0.3))
		"booster":
			loft([ring(-hl, 0.05, 0.05, 8), ring(-hl * 0.5, s.x, s.y, 8), ring(hl, s.x, s.y, 8)], Pal.CREAM)
			box(Vector3(0, 0, hl - 0.1), Vector3(s.x * 1.4, 0.04, 0.3), Pal.CORAL, false)
			box(Vector3(0, 0, hl - 0.1), Vector3(0.04, s.y * 1.4, 0.3), Pal.CORAL, false)


func prop_blades(center: Vector3, diameter: float, col: Color, blades: int) -> void:
	for i in blades:
		var a := TAU * i / blades
		var dir := Vector3(cos(a), sin(a), 0)
		var side := Vector3(-sin(a), cos(a), 0)
		var r := diameter * 0.5
		var w := 0.09
		quad(center + side * w, center + dir * r + side * w * 0.6, center + dir * r - side * w * 0.6, center - side * w, col)
		quad(center - side * w, center + dir * r - side * w * 0.6, center + dir * r + side * w * 0.6, center + side * w, col.darkened(0.15))


func _gear(kind: String, g: Dictionary, s: Vector3, col: Color) -> void:
	var h := float(g.height)
	match kind:
		"tailwheel":
			box(Vector3(0, -h * 0.35, 0.05), Vector3(0.06, h * 0.7, 0.06), col)
			wheel_x(Vector3(0, -h + 0.13, 0.12), 0.13, 0.08, Pal.INK, 8)
		"wheel":
			box(Vector3(0, -h * 0.4, 0), Vector3(0.08, h * 0.8, 0.08), col)
			wheel_x(Vector3(0, -h + 0.26, 0), 0.26, 0.16, Pal.INK, 10)
			box(Vector3(0, -h + 0.42, 0), Vector3(0.24, 0.05, 0.5), col.lightened(0.15), false)
		"heavywheel":
			box(Vector3(0, -h * 0.4, 0), Vector3(0.14, h * 0.8, 0.14), col)
			for x in [-0.17, 0.17]:
				wheel_x(Vector3(x, -h + 0.34, 0), 0.34, 0.2, Pal.INK, 10)
		"ski":
			box(Vector3(0, -h * 0.45, 0), Vector3(0.07, h * 0.9, 0.07), col)
			box(Vector3(0, -h + 0.04, 0), Vector3(0.32, 0.06, s.z), Pal.CREAM)
			box(Vector3(0, -h + 0.12, -s.z * 0.5 - 0.05), Vector3(0.32, 0.06, 0.2), Pal.CREAM)
		"float":
			box(Vector3(0, -h * 0.35, -0.3), Vector3(0.06, h * 0.7, 0.06), col)
			box(Vector3(0, -h * 0.35, 0.4), Vector3(0.06, h * 0.7, 0.06), col)
			var hl := s.z * 0.5
			var y := -h + 0.22
			loft([ring(-hl, 0.1, 0.1, 6, 0, 0, y + 0.08), ring(-hl * 0.6, s.x * 0.6, 0.44, 6, 0, 0, y), ring(hl * 0.7, s.x * 0.6, 0.44, 6, 0, 0, y), ring(hl, 0.2, 0.15, 6, 0, 0, y)], Pal.CORAL)


func _util(kind: String, s: Vector3, col: Color) -> void:
	match kind:
		"chute":
			cylinder(-s.z * 0.5, s.z * 0.5, s.x * 0.5, s.x * 0.45, 8, col)
			box(Vector3(0, 0, s.z * 0.5), Vector3(s.x * 0.7, s.y * 0.7, 0.04), Pal.CORAL, false)
		"flaps":
			box(Vector3.ZERO, s, col)
			box(Vector3(0, s.y * 0.5, 0), Vector3(s.x * 0.8, 0.02, s.z * 0.3), Pal.INK, false)
		"light":
			cylinder(-s.z * 0.5, s.z * 0.5, s.x * 0.3, s.x * 0.5, 8, Pal.METAL)
			cylinder(-s.z * 0.5 - 0.01, -s.z * 0.5, s.x * 0.45, s.x * 0.45, 8, Color("fff6b0"))
		"hook":
			box(Vector3.ZERO, s, col.darkened(0.1))
			box(Vector3(0, -s.y * 0.5, 0), Vector3(s.x * 0.8, 0.02, s.z * 0.8), Pal.INK, false)
		"weather":
			box(Vector3(0, 0, 0), Vector3(0.05, s.y, 0.05), Pal.METAL)
			for i in 3:
				var a := TAU * i / 3.0
				box(Vector3(cos(a) * 0.12, s.y * 0.45, sin(a) * 0.12), Vector3(0.08, 0.08, 0.08), Pal.CORAL)


# ======================================================================= helpers
## Mesh of one part in its own local space (editor, debris, icons).
static func part_mesh(p: Dictionary) -> ArrayMesh:
	var g := MeshGen.new()
	var c := p.duplicate()
	c.pos = [0, 0, 0]
	g.add_part(c, true)
	return g.commit()


## Separate propeller mesh (spun in flight), centred at the hub.
static func prop_mesh(kind: String) -> ArrayMesh:
	var g := MeshGen.new()
	match kind:
		"radial": g.prop_blades(Vector3.ZERO, 1.4, Pal.INK, 3)
		"turboprop": g.prop_blades(Vector3.ZERO, 1.25, Pal.INK, 4)
		"electric": g.prop_blades(Vector3.ZERO, 0.8, Pal.CREAM, 3)
		"inline": g.prop_blades(Vector3.ZERO, 1.0, Pal.INK, 2)
		_: g.prop_blades(Vector3.ZERO, 0.95, Pal.WOOD, 2)
	return g.commit()


## Prop hub offset (part local) for spinning props.
static func prop_hub(kind: String, s: Vector3) -> Vector3:
	var hl := s.z * 0.5
	match kind:
		"prop": return Vector3(0, 0, -hl - 0.12)
		"pusher": return Vector3(0, 0, hl + 0.12)
		"inline": return Vector3(0, 0, -hl - 0.15)
		"radial": return Vector3(0, 0, -hl - 0.18)
		"electric": return Vector3(0, 0, -hl - 0.1)
		"turboprop": return Vector3(0, 0, -hl - 0.15)
	return Vector3.INF
