class_name Overlap
## Oriented bounding box intersection (separating axis theorem).


static func obb(ta: Transform3D, ha: Vector3, tb: Transform3D, hb: Vector3) -> bool:
	var a_ax := [ta.basis.x.normalized(), ta.basis.y.normalized(), ta.basis.z.normalized()]
	var b_ax := [tb.basis.x.normalized(), tb.basis.y.normalized(), tb.basis.z.normalized()]
	var d := tb.origin - ta.origin
	var axes: Array = a_ax + b_ax
	for i in 3:
		for j in 3:
			var c: Vector3 = (a_ax[i] as Vector3).cross(b_ax[j])
			if c.length_squared() > 1e-6:
				axes.append(c.normalized())
	for ax in axes:
		var ra := absf((a_ax[0] as Vector3).dot(ax)) * ha.x + absf((a_ax[1] as Vector3).dot(ax)) * ha.y + absf((a_ax[2] as Vector3).dot(ax)) * ha.z
		var rb := absf((b_ax[0] as Vector3).dot(ax)) * hb.x + absf((b_ax[1] as Vector3).dot(ax)) * hb.y + absf((b_ax[2] as Vector3).dot(ax)) * hb.z
		if absf(d.dot(ax)) > ra + rb:
			return false
	return true


## Ray vs OBB, returns distance or -1.
static func ray_obb(origin: Vector3, dir: Vector3, t: Transform3D, h: Vector3) -> float:
	var inv := t.affine_inverse()
	var o := inv * origin
	var dv := (inv.basis * dir)
	var tmin := -INF
	var tmax := INF
	for i in 3:
		var oi := o[i]
		var di := dv[i]
		var hi := h[i]
		if absf(di) < 1e-8:
			if oi < -hi or oi > hi:
				return -1.0
		else:
			var t1 := (-hi - oi) / di
			var t2 := (hi - oi) / di
			if t1 > t2:
				var tmp := t1
				t1 = t2
				t2 = tmp
			tmin = maxf(tmin, t1)
			tmax = minf(tmax, t2)
			if tmin > tmax:
				return -1.0
	if tmax < 0.0:
		return -1.0
	return maxf(tmin, 0.0)
