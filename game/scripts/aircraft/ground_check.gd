class_name GroundCheck
## How a design stands and rolls on its gear – used by the statistics panel so that a design
## that can never take off (tips over, scrapes, cannot lift its nose, crushes a wheel) is not
## shown as "all green".
##
## Aircraft space: -Z is forward, +Y is up. Pitch angles are nose-up positive.

const ROTATE_ANGLE := 7.0          # degrees of nose-up attitude needed to lift off
const CLEARANCE := 0.04


static func _pitch(v: Vector3, a: float) -> Vector3:
	# rotate about X so that the nose (-Z) goes up for a > 0
	var c := cos(a)
	var s := sin(a)
	return Vector3(v.x, v.y * c - v.z * s, v.y * s + v.z * c)


static func _box_corners(p: Dictionary) -> Array:
	var bx: Array = PartGeo.box(p)
	var t: Transform3D = bx[0]
	var h: Vector3 = bx[1]
	var out: Array = []
	for sx in [-1.0, 1.0]:
		for sy in [-1.0, 1.0]:
			for sz in [-1.0, 1.0]:
				out.append(t * Vector3(h.x * sx, h.y * sy, h.z * sz))
	return out


## Returns {issues: Array[String], stance: float (deg), wheel_loads: Array}
static func analyze(design: AircraftDesign, s: Dictionary) -> Dictionary:
	var out := {"issues": [], "stance": 0.0, "wheel_loads": []}
	var issues: Array = out.issues
	var com: Vector3 = s.com
	var weight: float = float(s.mass) * Aero.G
	# --- engines must push forwards
	for e in s.engines:
		if (e.dir as Vector3).dot(Vector3(0, 0, -1)) < 0.5:
			issues.append("Ein Motor zeigt nicht nach vorn")  # i18n
			break
	# --- wheels (floats only matter on water)
	var wheels: Array = []
	var bad_dir := false
	for p in design.parts:
		var w := PartGeo.wheel(p)
		if w.is_empty() or w.float:
			continue
		if (w.dir as Vector3).y > -0.7:
			bad_dir = true
			continue
		w["pt"] = (w.top as Vector3) + (w.dir as Vector3) * float(w.length) * 0.85
		w["name"] = DB.part(p.id).name
		wheels.append(w)
	if bad_dir:
		issues.append("Ein Fahrwerk zeigt nicht nach unten")  # i18n
	if wheels.is_empty():
		return out
	# corners of everything that is not gear: these must stay off the ground
	var body_pts: Array = []
	var body_names: Array = []
	for p in design.parts:
		var d := DB.part(p.id)
		if d.has("gear"):
			continue
		for c in _box_corners(p):
			body_pts.append(c)
			body_names.append(d.name)
	# --- resting attitude: the pitch at which the wheels touching the ground bracket the CoM
	var stance := INF
	var support: Array = []
	var a_deg := -20.0
	while a_deg <= 30.0:
		var a := deg_to_rad(a_deg)
		var low := INF
		for w in wheels:
			low = minf(low, _pitch(w.pt, a).y)
		var cz := _pitch(com, a).z
		var front := false
		var back := false
		var sup: Array = []
		for w in wheels:
			var q := _pitch(w.pt, a)
			if q.y < low + 0.04:
				sup.append(w)
				front = front or q.z <= cz - 0.15
				back = back or q.z >= cz + 0.15
		if front and back and absf(a_deg) < absf(stance):
			stance = a_deg
			support = sup
		a_deg += 0.5
	if stance == INF:
		var min_z := INF
		var max_z := -INF
		for w in wheels:
			min_z = minf(min_z, (w.pt as Vector3).z)
			max_z = maxf(max_z, (w.pt as Vector3).z)
		if com.z < min_z:
			issues.append("Kippt auf die Nase: Fahrwerk weiter nach vorn")  # i18n
		else:
			issues.append("Kippt nach hinten: Fahrwerk weiter nach hinten oder ein Spornrad anbauen")  # i18n
		return out
	out.stance = stance
	if stance > 15.0:
		issues.append("Steht zu schräg auf dem Fahrwerk – Räder anders anbauen")  # i18n
	elif stance < -1.5:
		issues.append("Nase zeigt nach unten: der Flügel drückt aufs Bugrad – Bugrad länger oder Hauptfahrwerk kürzer")  # i18n
	var ar := deg_to_rad(stance)
	# --- sideways: the wheels on the ground must be left and right of the CoM
	var min_x := INF
	var max_x := -INF
	for w in support:
		min_x = minf(min_x, (w.pt as Vector3).x)
		max_x = maxf(max_x, (w.pt as Vector3).x)
	if min_x > com.x - 0.3 or max_x < com.x + 0.3:
		issues.append("Kippt zur Seite: Fahrwerk links und rechts anbauen")  # i18n
	# --- nothing else may touch the ground while standing ...
	var ground := INF
	for w in wheels:
		ground = minf(ground, _pitch(w.pt, ar).y)
	for i in body_pts.size():
		if _pitch(body_pts[i], ar).y < ground - CLEARANCE:
			issues.append(TranslationServer.translate("%s schleift am Boden – Fahrwerk höher oder länger") % TranslationServer.translate(body_names[i]))
			break
	# ... nor when the nose is lifted for take-off (tail strike)
	if stance < ROTATE_ANGLE:
		var ra := deg_to_rad(ROTATE_ANGLE)
		var g2 := INF
		for w in wheels:
			g2 = minf(g2, _pitch(w.pt, ra).y)
		for i in body_pts.size():
			if _pitch(body_pts[i], ra).y < g2 - CLEARANCE:
				issues.append(TranslationServer.translate("Beim Hochziehen setzt %s auf – Hauptfahrwerk weiter nach hinten oder länger") % TranslationServer.translate(body_names[i]))
				break
	# --- static wheel loads (lever rule between the front and rear wheels on the ground)
	var fz := INF
	var rz := -INF
	for w in support:
		var z := _pitch(w.pt, ar).z
		fz = minf(fz, z)
		rz = maxf(rz, z)
	var cz2 := _pitch(com, ar).z
	var front_share := 0.5 if rz - fz < 0.05 else clampf((rz - cz2) / (rz - fz), 0.0, 1.0)
	var n_front := 0
	var n_rear := 0
	for w in support:
		var z := _pitch(w.pt, ar).z
		if rz - fz < 0.05 or z - fz < rz - z:
			n_front += 1
		else:
			n_rear += 1
	for w in support:
		var z := _pitch(w.pt, ar).z
		var load: float
		if rz - fz < 0.05:
			load = weight / support.size()
		elif z - fz < rz - z:
			load = weight * front_share / maxf(n_front, 1)
		else:
			load = weight * (1.0 - front_share) / maxf(n_rear, 1)
		out.wheel_loads.append({"name": w.name, "load": load, "max": float(w.max_load)})
		if load > float(w.max_load):
			issues.append(TranslationServer.translate("%s ist überlastet – stärkeres Fahrwerk oder anders verteilen") % TranslationServer.translate(w.name))
			break
	return out
