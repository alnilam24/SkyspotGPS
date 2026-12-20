class_name PartGeo
## Pure geometry helpers for placed parts: transforms, sizes, attach points, lifting surfaces,
## wheels and scaled values. Works on plain dictionaries so it is easy to test headless.
##
## Placed part dictionary:
##   {uid:int, id:String, pos:[x,y,z], rot:[x,y,z,w], mir:bool, color:"rrggbb", params:{len,taper,round}}
## Aircraft frame: forward = -Z, up = +Y, right = +X.

const DEFAULT_PARAMS := {"len": 1.0, "taper": 1.0, "round": 0.6}


static func def_of(p: Dictionary) -> Dictionary:
	return DB.part(p.id)


static func params(p: Dictionary) -> Dictionary:
	var d := def_of(p)
	var out := DEFAULT_PARAMS.duplicate()
	if d.has("taper_default"):
		out.taper = d.taper_default
	var pp: Dictionary = p.get("params", {})
	for k in pp:
		out[k] = pp[k]
	return out


static func basis(p: Dictionary) -> Basis:
	var r: Array = p.get("rot", [0, 0, 0, 1])
	var b := Basis(Quaternion(r[0], r[1], r[2], r[3]).normalized())
	if p.get("mir", false):
		b = b * Basis.from_scale(Vector3(-1, 1, 1))
	return b


static func rot_basis(p: Dictionary) -> Basis:
	## Rotation only (no mirror) – used for collision shapes.
	var r: Array = p.get("rot", [0, 0, 0, 1])
	return Basis(Quaternion(r[0], r[1], r[2], r[3]).normalized())


static func xform(p: Dictionary) -> Transform3D:
	var pos: Array = p.pos
	return Transform3D(basis(p), Vector3(pos[0], pos[1], pos[2]))


static func is_segment(d: Dictionary) -> bool:
	return d.get("segment", false)


## Size [w,h,l] including stretch params.
static func size(p: Dictionary) -> Vector3:
	var d := def_of(p)
	var s: Array = d.size
	var v := Vector3(s[0], s[1], s[2])
	if is_segment(d):
		v.z *= float(params(p).len)
	return v


## Factor for volume-type values (fuel, cargo) of stretched / tapered segments.
static func volume_factor(p: Dictionary) -> float:
	var d := def_of(p)
	if not is_segment(d):
		return 1.0
	var pr := params(p)
	var t := float(pr.taper)
	var base_t := float(d.get("taper_default", 1.0))
	var area_f := (1.0 + t + t * t) / 3.0 / ((1.0 + base_t + base_t * base_t) / 3.0)
	return float(pr.len) * area_f


static func mass(p: Dictionary) -> float:
	var d := def_of(p)
	var m := float(d.mass)
	if is_segment(d):
		m *= lerpf(1.0, float(params(p).len), 0.85)
	return m


static func price(p: Dictionary) -> int:
	var d := def_of(p)
	var c := float(d.price)
	if is_segment(d):
		c *= lerpf(1.0, float(params(p).len), 0.6)
	return int(round(c))


static func drag(p: Dictionary) -> float:
	var d := def_of(p)
	var c := float(d.drag)
	if is_segment(d):
		var pr := params(p)
		# Long segments add surface friction, rounding reduces form drag.
		c *= lerpf(1.0, float(pr.len), 0.5) * lerpf(1.15, 0.85, float(pr.round))
	return c


static func fuel(p: Dictionary) -> float:
	return float(def_of(p).get("fuel", 0.0)) * volume_factor(p)


static func battery(p: Dictionary) -> float:
	return float(def_of(p).get("battery", 0.0)) * volume_factor(p)


static func cargo_vol(p: Dictionary) -> float:
	return floor(float(def_of(p).get("cargo_vol", 0.0)) * volume_factor(p))


static func cargo_kg(p: Dictionary) -> float:
	return float(def_of(p).get("cargo_kg", 0.0)) * volume_factor(p)


## Attach points in part-local space: Array of [Vector3 pos, Vector3 normal].
static func local_attach(p: Dictionary) -> Array:
	var d := def_of(p)
	var out: Array = []
	if is_segment(d):
		var s := size(p)
		var t := float(params(p).taper)
		var hl := s.z * 0.5
		out.append([Vector3(0, 0, -hl), Vector3(0, 0, -1)])
		out.append([Vector3(0, 0, hl), Vector3(0, 0, 1)])
		var zs := [0.0] if s.z < 1.5 else [-s.z * 0.25, s.z * 0.25]
		for z in zs:
			var k := lerpf(1.0, t, (z + hl) / s.z)   # width scale at this z
			out.append([Vector3(s.x * 0.5 * k, 0, z), Vector3(1, 0, 0)])
			out.append([Vector3(-s.x * 0.5 * k, 0, z), Vector3(-1, 0, 0)])
			out.append([Vector3(0, s.y * 0.5 * k, z), Vector3(0, 1, 0)])
			out.append([Vector3(0, -s.y * 0.5 * k, z), Vector3(0, -1, 0)])
		return out
	for a in d.get("attach", []):
		out.append([Vector3(a[0], a[1], a[2]), Vector3(a[3], a[4], a[5])])
	return out


## Attach points in aircraft space.
static func world_attach(p: Dictionary) -> Array:
	var t := xform(p)
	var out: Array = []
	for a in local_attach(p):
		out.append([t * a[0], (t.basis * a[1]).normalized()])
	return out


## Oriented box used for collision, picking and overlap tests: [Transform3D (rotation only), Vector3 half extents].
static func box(p: Dictionary) -> Array:
	var d := def_of(p)
	var s := size(p)
	var center := Vector3.ZERO
	if d.has("wing"):
		var w: Dictionary = d.wing
		if w.axis == "y":
			center = Vector3(0, w.span * 0.5, 0)
		else:
			center = Vector3(w.span * 0.5, 0.6 if w.biplane else 0.0, 0)
			if w.dihedral != 0:
				var a := deg_to_rad(float(w.dihedral))
				center = Vector3(cos(a), sin(a), 0) * w.span * 0.5
				s = Vector3(w.span * cos(a), w.span * sin(a) + w.thick, s.z)
	elif d.has("gear"):
		center = Vector3(0, -s.y * 0.5, 0)
	elif is_segment(d):
		var t := float(params(p).taper)
		s = Vector3(s.x * (1.0 + t) * 0.5, s.y * (1.0 + t) * 0.5, s.z)
	elif d.mesh.kind == "droptank":
		center = Vector3(0, -0.25, 0)
	elif d.mesh.kind == "pod":
		center = Vector3(0.25, 0, 0)
	var origin := xform(p) * center
	var rb := rot_basis(p)
	return [Transform3D(rb, origin), s * 0.5]


## Lifting surfaces of a placed part, in aircraft space.
## Each: {pos, normal, fwd, span_dir, area, cla, stall, k, role, uid}
static func surfaces(p: Dictionary) -> Array:
	var d := def_of(p)
	if not d.has("wing"):
		return []
	var w: Dictionary = d.wing
	var t := xform(p)
	var b := t.basis
	var area := float(w.span) * float(w.chord) * (1.0 + float(w.taper)) * 0.5
	var out: Array = []
	var span_l := Vector3(1, 0, 0)
	var norm_l := Vector3(0, 1, 0)
	if w.axis == "y":
		span_l = Vector3(0, 1, 0)
		norm_l = Vector3(1, 0, 0)
	elif float(w.dihedral) != 0.0:
		var a := deg_to_rad(float(w.dihedral))
		span_l = Vector3(cos(a), sin(a), 0)
		norm_l = Vector3(-sin(a), cos(a), 0)
	var sweep_off := tan(deg_to_rad(float(w.sweep))) * float(w.span) * 0.42
	var ac_l := span_l * float(w.span) * 0.42 + Vector3(0, 0, sweep_off - float(w.chord) * 0.15)
	var layers := [Vector3.ZERO]
	if w.biplane:
		layers = [Vector3.ZERO, Vector3(0, 1.2, 0)]
	for off in layers:
		out.append({
			"pos": t * (ac_l + off),
			"normal": (b * norm_l).normalized(),
			"fwd": (b * Vector3(0, 0, -1)).normalized(),
			"span_dir": (b * span_l).normalized(),
			"area": area,
			"cla": float(w.cla),
			"stall": deg_to_rad(float(w.stall)),
			"k": float(w.k),
			"role": w.role,
			"uid": p.uid,
		})
	return out


## Wheels / skids / floats of a gear part in aircraft space:
## {top (strut attach), dir (down), length, max_load, max_sink, steer, retract, ski, float, buoy, uid}
static func wheel(p: Dictionary) -> Dictionary:
	var d := def_of(p)
	if not d.has("gear"):
		return {}
	var g: Dictionary = d.gear
	var t := xform(p)
	var out := g.duplicate()
	out["top"] = t.origin
	out["dir"] = (t.basis * Vector3(0, -1, 0)).normalized()
	out["length"] = float(g.height)
	out["uid"] = p.uid
	return out


## Engine thrust point & direction in aircraft space.
static func engine(p: Dictionary) -> Dictionary:
	var d := def_of(p)
	if not d.has("engine"):
		return {}
	var out: Dictionary = d.engine.duplicate()
	var t := xform(p)
	out["pos"] = t.origin
	out["dir"] = (t.basis * Vector3(0, 0, -1)).normalized()
	out["uid"] = p.uid
	return out


static func mirror_quat(q: Array) -> Array:
	## Quaternion of S*R*S with S = reflection across the YZ plane.
	return [q[0], -q[1], -q[2], q[3]]


static func mirrored_copy(p: Dictionary, mirror_x: float) -> Dictionary:
	var c := p.duplicate(true)
	var pos: Array = c.pos
	c.pos = [2.0 * mirror_x - pos[0], pos[1], pos[2]]
	c.rot = mirror_quat(c.rot)
	c.mir = not p.get("mir", false)
	return c
