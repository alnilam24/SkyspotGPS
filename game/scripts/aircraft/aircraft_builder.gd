class_name AircraftBuilder
## Turns an AircraftDesign into render + physics data for one RigidBody3D:
## one merged mesh (plus outline), compound collision boxes, spinning props, retractable gear.


## Copy of the design rotated so the cockpit faces -Z (flight direction always comes from the
## cockpit, never from an engine – pushers and odd layouts just work).
static func normalized(design: AircraftDesign) -> AircraftDesign:
	var d := design.duplicate_design()
	var ck := d.cockpit()
	if ck.is_empty():
		return d
	var r: Array = ck.rot
	var qc := Quaternion(r[0], r[1], r[2], r[3]).normalized()
	if qc.is_equal_approx(Quaternion.IDENTITY):
		return d
	var inv := qc.inverse()
	for p in d.parts:
		var pr: Array = p.rot
		var q := (inv * Quaternion(pr[0], pr[1], pr[2], pr[3])).normalized()
		var pos := inv * Vector3(p.pos[0], p.pos[1], p.pos[2])
		p.rot = [q.x, q.y, q.z, q.w]
		p.pos = [pos.x, pos.y, pos.z]
	return d


## Returns {mesh, outline, shapes:[{shape, xform, uid}], props:[{mesh, pos, basis, uid, kind}],
##          retract:[{mesh, uid}], lights:[{pos, dir}], booster:[{pos, dir}], chute_pos}
static func build(design: AircraftDesign, with_outline := true) -> Dictionary:
	var g := MeshGen.new()
	var out := {"shapes": [], "props": [], "retract": [], "lights": [], "booster": [], "chute_pos": Vector3.INF}
	for p in design.parts:
		var d := DB.part(p.id)
		g.add_part(p, false, true)
		var bx: Array = PartGeo.box(p)
		var shape := BoxShape3D.new()
		var half: Vector3 = bx[1]
		if d.has("gear"):
			# collision box only around the strut top; wheels use ray suspension
			half = Vector3(half.x, 0.15, half.z)
			var t: Transform3D = PartGeo.xform(p)
			shape.size = half * 2.0
			out.shapes.append({"shape": shape, "xform": Transform3D(PartGeo.rot_basis(p), t.origin + t.basis * Vector3(0, -0.15, 0)), "uid": p.uid})
		else:
			shape.size = (half * 2.0).max(Vector3.ONE * 0.08)
			out.shapes.append({"shape": shape, "xform": bx[0], "uid": p.uid})
		var kind: String = d.mesh.kind
		var hub := MeshGen.prop_hub(kind, PartGeo.size(p))
		if hub != Vector3.INF:
			var t2: Transform3D = PartGeo.xform(p)
			out.props.append({"mesh": MeshGen.prop_mesh(kind), "pos": t2 * hub, "basis": PartGeo.rot_basis(p), "uid": p.uid, "kind": kind})
		if d.has("gear") and d.gear.retract:
			out.retract.append({"mesh": MeshGen.part_mesh(p), "uid": p.uid, "top": PartGeo.xform(p).origin})
		match d.get("util", ""):
			"light":
				var t3: Transform3D = PartGeo.xform(p)
				out.lights.append({"pos": t3.origin, "dir": (t3.basis * Vector3(0, 0, -1)).normalized()})
			"chute":
				out.chute_pos = PartGeo.xform(p).origin
		if d.has("engine") and int(d.engine.get("booster", 0)) > 0:
			var t4: Transform3D = PartGeo.xform(p)
			out.booster.append({"pos": t4 * Vector3(0, 0, PartGeo.size(p).z * 0.5 + 0.3), "dir": t4.basis * Vector3(0, 0, 1)})
	out["mesh"] = g.commit()
	out["outline"] = null    # smooth-shaded parts look cleaner without the inverted-hull outline
	return out


## Inertia (principal, body axes) and centre of mass for the given masses.
static func mass_properties(design: AircraftDesign, fuel_l: float, cargo: Array) -> Dictionary:
	var pts: Array = []
	for p in design.parts:
		var bx: Array = PartGeo.box(p)
		var m := PartGeo.mass(p)
		pts.append({"m": m, "pos": (bx[0] as Transform3D).origin, "half": bx[1]})
	# fuel spread over tanks proportionally
	var cap := 0.0
	for p in design.parts:
		cap += PartGeo.fuel(p)
	if cap > 0.0:
		for p in design.parts:
			var f := PartGeo.fuel(p)
			if f > 0.0:
				var bx2: Array = PartGeo.box(p)
				pts.append({"m": fuel_l * (f / cap) * Aero.FUEL_KG_PER_L, "pos": (bx2[0] as Transform3D).origin, "half": bx2[1]})
	for c in cargo:
		pts.append({"m": float(c.kg), "pos": c.pos, "half": Vector3(0.4, 0.4, 0.4)})
	var mt := 0.0
	var com := Vector3.ZERO
	for q in pts:
		mt += q.m
		com += (q.pos as Vector3) * float(q.m)
	mt = maxf(mt, 1.0)
	com /= mt
	var ix := 0.0
	var iy := 0.0
	var iz := 0.0
	for q in pts:
		var r: Vector3 = (q.pos as Vector3) - com
		var h: Vector3 = (q.half as Vector3) * 2.0
		var m: float = q.m
		ix += m * (r.y * r.y + r.z * r.z) + m * (h.y * h.y + h.z * h.z) / 12.0
		iy += m * (r.x * r.x + r.z * r.z) + m * (h.x * h.x + h.z * h.z) / 12.0
		iz += m * (r.x * r.x + r.y * r.y) + m * (h.x * h.x + h.y * h.y) / 12.0
	return {"mass": mt, "com": com, "inertia": Vector3(maxf(ix, 1.0), maxf(iy, 1.0), maxf(iz, 1.0))}


## Graph of touching parts (shared attach points or overlapping boxes).
static func adjacency(design: AircraftDesign) -> Dictionary:
	var adj := {}
	var attach := {}
	for p in design.parts:
		adj[p.uid] = []
		attach[p.uid] = PartGeo.world_attach(p)
	var n := design.parts.size()
	for i in n:
		var a: Dictionary = design.parts[i]
		for j in range(i + 1, n):
			var b: Dictionary = design.parts[j]
			if _touch(attach[a.uid], attach[b.uid]) or _boxes_touch(a, b):
				adj[a.uid].append(b.uid)
				adj[b.uid].append(a.uid)
	return adj


static func _touch(aa: Array, bb: Array) -> bool:
	for x in aa:
		for y in bb:
			if (x[0] as Vector3).distance_squared_to(y[0]) < 0.01:
				return true
	return false


static func _boxes_touch(a: Dictionary, b: Dictionary) -> bool:
	var ba: Array = PartGeo.box(a)
	var bb: Array = PartGeo.box(b)
	var ca: Vector3 = (ba[0] as Transform3D).origin
	var cb: Vector3 = (bb[0] as Transform3D).origin
	var ra: float = (ba[1] as Vector3).length() + 0.05
	var rb: float = (bb[1] as Vector3).length() + 0.05
	if ca.distance_to(cb) > ra + rb:
		return false
	return Overlap.obb(ba[0], (ba[1] as Vector3) + Vector3.ONE * 0.03, bb[0], (bb[1] as Vector3) + Vector3.ONE * 0.03)


## Parts still connected to the cockpit (or the first part) when `removed` are gone.
static func connected(design: AircraftDesign, adj: Dictionary, removed: Dictionary) -> Dictionary:
	var root := design.cockpit()
	if root.is_empty() or removed.has(root.uid):
		for p in design.parts:
			if not removed.has(p.uid):
				root = p
				break
	var seen := {}
	if root.is_empty():
		return seen
	var stack: Array = [root.uid]
	while not stack.is_empty():
		var u: int = stack.pop_back()
		if seen.has(u) or removed.has(u):
			continue
		seen[u] = true
		for v in adj.get(u, []):
			if not seen.has(v):
				stack.append(v)
	return seen
