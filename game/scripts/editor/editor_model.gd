class_name EditorModel
extends RefCounted
## Everything the hangar editor does to a design, without any rendering:
## snapping, mirror mode, selection, moving/rotating, shaping, painting, copy/paste,
## undo/redo and money (parts cost money when built in, 100 % refund when removed).

signal changed()
signal refused(reason: String)

const OVERLAP_SHRINK := 0.06
const MAX_UNDO := 80

var design: AircraftDesign
var selection: Array = []          # uids
var mirror := true
var mirror_x := 0.0
var step := 0.1                    # fine-adjust step in metres
var free_build := false            # creative mode / tests: no money
var clipboard: Array = []          # part dicts relative to the anchor at the origin
var _undo: Array = []
var _redo: Array = []


func _init(d: AircraftDesign = null) -> void:
	design = d if d != null else AircraftDesign.new()


# ============================================================ money
func _charge(before_price: int) -> bool:
	## Applies the price difference after a change. Returns false (and the caller reverts)
	## when the player cannot afford it.
	if free_build:
		return true
	var diff := design.total_price() - before_price
	if diff > 0 and GameState.money < diff:
		refused.emit(TranslationServer.translate("Nicht genug Geld (fehlen %s)") % Economy.format_money(diff - GameState.money))
		return false
	if diff != 0:
		GameState.add_money(-diff)
	return true


## Runs `op` as one undoable step. op returns false to abort.
func _apply(op: Callable) -> bool:
	var snapshot := design.to_dict()
	var price := design.total_price()
	if not op.call():
		_restore(snapshot)
		return false
	if not _charge(price):
		_restore(snapshot)
		return false
	_undo.append({"design": snapshot, "price": price})
	if _undo.size() > MAX_UNDO:
		_undo.pop_front()
	_redo.clear()
	_prune_selection()
	changed.emit()
	return true


func _restore(d: Dictionary) -> void:
	var nd := AircraftDesign.from_dict(d)
	design.parts = nd.parts
	design.next_uid = nd.next_uid
	design.name = nd.name


func can_undo() -> bool:
	return not _undo.is_empty()


func can_redo() -> bool:
	return not _redo.is_empty()


func undo() -> bool:
	return _step_history(_undo, _redo)


func redo() -> bool:
	return _step_history(_redo, _undo)


func _step_history(from: Array, to: Array) -> bool:
	if from.is_empty():
		return false
	var entry: Dictionary = from.back()
	var cur := design.to_dict()
	var cur_price := design.total_price()
	_restore(entry.design)
	if not _charge(cur_price):
		_restore(cur)
		return false
	from.pop_back()
	to.append({"design": cur, "price": cur_price})
	_prune_selection()
	changed.emit()
	return true


## Replaces the whole design (blueprint / shared code). Costs the price difference.
func load_design(d: AircraftDesign) -> bool:
	return _apply(func() -> bool:
		design.parts = d.duplicate_design().parts
		design.next_uid = d.next_uid
		design.name = d.name
		selection.clear()
		return true)


func clear_all() -> bool:
	return _apply(func() -> bool:
		design.parts = []
		selection.clear()
		return true)


# ============================================================ geometry queries
func part_by_uid(uid: int) -> Dictionary:
	return design.find(uid)


## Mirror partner of a part: same id, mirrored pose across the mirror plane.
func partner_of(p: Dictionary) -> Dictionary:
	var pos: Array = p.pos
	if absf(float(pos[0]) - mirror_x) < 0.02:
		return {}
	var want := Vector3(2.0 * mirror_x - float(pos[0]), pos[1], pos[2])
	for q in design.parts:
		if q.uid == p.uid or q.id != p.id:
			continue
		if Vector3(q.pos[0], q.pos[1], q.pos[2]).distance_to(want) < 0.02 and q.get("mir", false) != p.get("mir", false):
			return q
	return {}


func on_plane(p: Dictionary) -> bool:
	return absf(float(p.pos[0]) - mirror_x) < 0.02


## All attach points of the design in aircraft space: [{pos, normal, uid}]
func attach_points() -> Array:
	var out: Array = []
	for p in design.parts:
		for a in PartGeo.world_attach(p):
			out.append({"pos": a[0], "normal": a[1], "uid": p.uid})
	return out


## Free attach points (not touching another part's attach point or body).
func free_attach_points() -> Array:
	var pts := attach_points()
	var out: Array = []
	for a in pts:
		var used := false
		for b in pts:
			if b.uid != a.uid and (a.pos as Vector3).distance_squared_to(b.pos) < 0.01:
				used = true
				break
		if not used:
			out.append(a)
	return out


## Ray pick against part boxes. Returns {uid, dist, point} or {}.
func pick(origin: Vector3, dir: Vector3) -> Dictionary:
	var best := {}
	var best_d := INF
	for p in design.parts:
		var bx: Array = PartGeo.box(p)
		var d := Overlap.ray_obb(origin, dir, bx[0], (bx[1] as Vector3).max(Vector3.ONE * 0.06))
		if d >= 0.0 and d < best_d:
			best_d = d
			best = {"uid": p.uid, "dist": d, "point": origin + dir * d}
	return best


## Nearest attach point of part `uid` to a point.
func nearest_attach(uid: int, point: Vector3) -> Dictionary:
	var p := design.find(uid)
	if p.is_empty():
		return {}
	var best := {}
	var bd := INF
	for a in PartGeo.world_attach(p):
		var d := (a[0] as Vector3).distance_to(point)
		if d < bd:
			bd = d
			best = {"pos": a[0], "normal": a[1], "uid": uid}
	return best


func lowest_y() -> float:
	var low := INF
	for p in design.parts:
		for c in _box_corners(p):
			low = minf(low, c.y)
	return 0.0 if low == INF else low


func bounds() -> AABB:
	var ab := AABB()
	var first := true
	for p in design.parts:
		for c in _box_corners(p):
			if first:
				ab = AABB(c, Vector3.ZERO)
				first = false
			else:
				ab = ab.expand(c)
	return ab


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


# ============================================================ ghost group & snapping
## A ghost group is an Array of part dicts relative to an anchor (group[0]) placed at the
## origin. `rot` is the extra user rotation applied around the anchor.
static func single_group(id: String, color := "") -> Array:
	return [{"uid": 0, "id": id, "pos": [0, 0, 0], "rot": [0, 0, 0, 1], "mir": false, "color": color, "params": {}}]


static func _q(arr: Array) -> Quaternion:
	return Quaternion(arr[0], arr[1], arr[2], arr[3]).normalized()


static func _arr(q: Quaternion) -> Array:
	q = q.normalized()
	return [snappedf(q.x, 0.00001), snappedf(q.y, 0.00001), snappedf(q.z, 0.00001), snappedf(q.w, 0.00001)]


## Applies a rotation (around the origin) and an optional mirror to a group.
static func transform_group(group: Array, rot: Quaternion, mir: bool) -> Array:
	var out: Array = []
	for g in group:
		var c: Dictionary = g.duplicate(true)
		if mir:
			c = PartGeo.mirrored_copy(c, 0.0)
		var pos := Vector3(c.pos[0], c.pos[1], c.pos[2])
		pos = rot * pos
		c.pos = [pos.x, pos.y, pos.z]
		c.rot = _arr(rot * _q(c.rot))
		out.append(c)
	return out


## Snaps a group to the attach point `target` ({pos, normal}). Returns the placed parts
## (aircraft space) or [] if nothing fits. Tries the user's orientation first, then the
## mirrored one, then rotates the anchor's main attach point onto the target.
static func snap_group(group: Array, rot: Quaternion, target: Dictionary) -> Array:
	var tn: Vector3 = target.normal
	var tp: Vector3 = target.pos
	var best: Array = []
	var best_dot := 2.0
	# 1) the anchor's main attach point (wing root, gear top, engine mount …), maybe mirrored
	for mir in [false, true]:
		var g := transform_group(group, rot, mir)
		var att := PartGeo.world_attach(g[0])
		if not att.is_empty() and (att[0][1] as Vector3).dot(tn) < -0.9:
			best_dot = -1.0
			best = [g, att[0][0]]
			break
	# 2) any attach point facing the target
	if best.is_empty():
		for mir in [false, true]:
			var g := transform_group(group, rot, mir)
			for a in PartGeo.world_attach(g[0]):
				var dt: float = (a[1] as Vector3).dot(tn)
				if dt < best_dot - 0.001:
					best_dot = dt
					best = [g, a[0]]
	if best_dot > -0.9:
		# rotate the anchor's first attach point onto the target
		var g2 := transform_group(group, rot, false)
		var att := PartGeo.world_attach(g2[0])
		if att.is_empty():
			return []
		var n0: Vector3 = att[0][1]
		var q := _arc(n0, -tn)
		var g3 := transform_group(group, q * rot, false)
		best = [g3, PartGeo.world_attach(g3[0])[0][0]]
	var placed: Array = best[0]
	var off: Vector3 = tp - (best[1] as Vector3)
	for c in placed:
		c.pos = [snappedf(c.pos[0] + off.x, 0.001), snappedf(c.pos[1] + off.y, 0.001), snappedf(c.pos[2] + off.z, 0.001)]
	return placed


static func _arc(from: Vector3, to: Vector3) -> Quaternion:
	from = from.normalized()
	to = to.normalized()
	var d := from.dot(to)
	if d > 0.9999:
		return Quaternion.IDENTITY
	if d < -0.9999:
		var axis := Vector3.UP if absf(from.y) < 0.9 else Vector3.RIGHT
		return Quaternion(axis.cross(from).normalized(), PI)
	return Quaternion(from.cross(to).normalized(), acos(d))


## Group placed freely at a point (first part, or no attach point under the cursor).
static func place_free(group: Array, rot: Quaternion, at: Vector3) -> Array:
	var g := transform_group(group, rot, false)
	for c in g:
		c.pos = [snappedf(c.pos[0] + at.x, 0.001), snappedf(c.pos[1] + at.y, 0.001), snappedf(c.pos[2] + at.z, 0.001)]
	return g


## Parts that would be added for a placed group (adds mirror copies in mirror mode).
func with_mirror(placed: Array) -> Array:
	var out: Array = placed.duplicate(true)
	if not mirror:
		return out
	for c in placed:
		if absf(float(c.pos[0]) - mirror_x) > 0.02:
			out.append(PartGeo.mirrored_copy(c, mirror_x))
	return out


## "" if the parts can be added, otherwise a readable reason.
func check_place(parts: Array, ignore: Array = []) -> String:
	if design.count() + parts.size() - ignore.size() > AircraftDesign.MAX_PARTS:
		return TranslationServer.translate("Höchstens %d Teile pro Flugzeug") % AircraftDesign.MAX_PARTS
	for c in parts:
		if not GameState.is_unlocked(c.id) and not free_build:
			return TranslationServer.translate("Teil noch nicht erforscht")
	for i in parts.size():
		for j in range(i + 1, parts.size()):
			if _overlap(parts[i], parts[j]):
				return TranslationServer.translate("Teile überschneiden sich")
		for q in design.parts:
			if ignore.has(q.uid):
				continue
			if _overlap(parts[i], q):
				return TranslationServer.translate("Überschneidet sich mit %s") % TranslationServer.translate(DB.part(q.id).name)
	if not free_build:
		var cost := 0
		for c in parts:
			cost += PartGeo.price(c)
		for u in ignore:
			var q := design.find(u)
			if not q.is_empty():
				cost -= PartGeo.price(q)
		if cost > GameState.money:
			return TranslationServer.translate("Nicht genug Geld")
	return ""


static func _overlap(a: Dictionary, b: Dictionary) -> bool:
	var ba: Array = PartGeo.box(a)
	var bb: Array = PartGeo.box(b)
	var ha: Vector3 = ((ba[1] as Vector3) - Vector3.ONE * OVERLAP_SHRINK).max(Vector3.ONE * 0.01)
	var hb: Vector3 = ((bb[1] as Vector3) - Vector3.ONE * OVERLAP_SHRINK).max(Vector3.ONE * 0.01)
	var ca: Vector3 = (ba[0] as Transform3D).origin
	var cb: Vector3 = (bb[0] as Transform3D).origin
	if ca.distance_to(cb) > ha.length() + hb.length():
		return false
	return Overlap.obb(ba[0], ha, bb[0], hb)


## Adds parts (already including mirror copies). Returns their new uids.
func add_parts(parts: Array) -> Array:
	var uids: Array = []
	var reason := check_place(parts)
	if reason != "":
		refused.emit(reason)
		return uids
	_apply(func() -> bool:
		for c in parts:
			var added := design.add_dict(c)
			uids.append(added.uid)
		return true)
	return uids


# ============================================================ selection & edits
func select(uid: int, add := false) -> void:
	if not add:
		selection.clear()
	if uid >= 0:
		if selection.has(uid) and add:
			selection.erase(uid)
		elif not selection.has(uid):
			selection.append(uid)
	changed.emit()


func select_all() -> void:
	selection.clear()
	for p in design.parts:
		selection.append(p.uid)
	changed.emit()


func _prune_selection() -> void:
	var keep: Array = []
	for u in selection:
		if not design.find(u).is_empty():
			keep.append(u)
	selection = keep


## Selected parts plus (in mirror mode) their partners.
func affected() -> Array:
	var out: Array = []
	for u in selection:
		var p := design.find(u)
		if p.is_empty():
			continue
		if not out.has(p.uid):
			out.append(p.uid)
		if mirror:
			var q := partner_of(p)
			if not q.is_empty() and not out.has(q.uid):
				out.append(q.uid)
	return out


func delete_selection() -> bool:
	if selection.is_empty():
		return false
	var gone := affected()
	return _apply(func() -> bool:
		for u in gone:
			design.remove(u)
		selection.clear()
		return true)


## Moves the selection; mirror partners move mirrored. Refused when it would overlap.
func move_selection(delta: Vector3) -> bool:
	if selection.is_empty():
		return false
	return _transform_selection(func(p: Dictionary, partner_side: bool) -> void:
		var d := Vector3(-delta.x, delta.y, delta.z) if partner_side else delta
		p.pos = [snappedf(p.pos[0] + d.x, 0.001), snappedf(p.pos[1] + d.y, 0.001), snappedf(p.pos[2] + d.z, 0.001)])


## Rotates each selected part 90° (steps) around `axis` (aircraft space) about the selection centre.
func rotate_selection(axis: Vector3, steps := 1) -> bool:
	if selection.is_empty():
		return false
	var q := Quaternion(axis.normalized(), PI * 0.5 * steps)
	var c := Vector3.ZERO
	for u in selection:
		var p := design.find(u)
		c += Vector3(p.pos[0], p.pos[1], p.pos[2])
	c /= float(selection.size())
	return _transform_selection(func(p: Dictionary, partner_side: bool) -> void:
		var qq := q
		var cc := c
		if partner_side:
			qq = _q(PartGeo.mirror_quat(_arr(q)))
			cc = Vector3(2.0 * mirror_x - c.x, c.y, c.z)
		var pos := cc + qq * (Vector3(p.pos[0], p.pos[1], p.pos[2]) - cc)
		p.pos = [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)]
		p.rot = _arr(qq * _q(p.rot)))


## Applies `f(part, is_partner_side)` to the selection and mirror partners as one step.
func _transform_selection(f: Callable) -> bool:
	var sel := selection.duplicate()
	var plan: Array = []        # [uid, partner_side]
	var seen := {}
	for u in sel:
		var p := design.find(u)
		if p.is_empty() or seen.has(u):
			continue
		seen[u] = true
		plan.append([u, false])
		if mirror:
			var q := partner_of(p)
			if not q.is_empty() and not seen.has(q.uid):
				seen[q.uid] = true
				plan.append([q.uid, true])
	var moved: Array = []
	for e in plan:
		moved.append(e[0])
	var ok := _apply(func() -> bool:
		for e in plan:
			f.call(design.find(e[0]), e[1])
		return _no_overlap(moved))
	if not ok:
		refused.emit(TranslationServer.translate("Geht nicht: Teile würden sich überschneiden"))
	return ok


func _no_overlap(uids: Array) -> bool:
	for u in uids:
		var p := design.find(u)
		for q in design.parts:
			if q.uid == u or (uids.has(q.uid) and q.uid < u):
				continue
			if _overlap(p, q):
				return false
	return true


## Shape parameters for selected segments (len, taper, round).
func set_param(key: String, value: float) -> bool:
	var targets: Array = []
	for u in affected():
		var p := design.find(u)
		if PartGeo.is_segment(DB.part(p.id)):
			targets.append(u)
	if targets.is_empty():
		return false
	return _apply(func() -> bool:
		for u in targets:
			var p := design.find(u)
			var pr: Dictionary = p.get("params", {}).duplicate()
			pr[key] = value
			p.params = pr
		return _no_overlap(targets))


func paint(uids: Array, color: String) -> bool:
	var targets: Array = []
	for u in uids:
		var p := design.find(u)
		if p.is_empty():
			continue
		targets.append(u)
		if mirror:
			var q := partner_of(p)
			if not q.is_empty():
				targets.append(q.uid)
	if targets.is_empty():
		return false
	return _apply(func() -> bool:
		for u in targets:
			design.find(u).color = color
		return true)


func copy_selection() -> int:
	clipboard.clear()
	if selection.is_empty():
		return 0
	var first := design.find(selection[0])
	var o := Vector3(first.pos[0], first.pos[1], first.pos[2])
	for u in selection:
		var c: Dictionary = design.find(u).duplicate(true)
		c.pos = [c.pos[0] - o.x, c.pos[1] - o.y, c.pos[2] - o.z]
		c.uid = 0
		clipboard.append(c)
	return clipboard.size()


func move_mirror_plane(dx: float) -> void:
	mirror_x = snappedf(mirror_x + dx, 0.001)
	changed.emit()


# ============================================================ derived info
func stats(cargo: Array = []) -> Dictionary:
	var s := AircraftStats.compute(design, {"cargo": cargo})
	if design.count() > 1:
		var adj := AircraftBuilder.adjacency(design)
		var con := AircraftBuilder.connected(design, adj, {})
		if con.size() < design.count():
			s.warnings.append("Nicht alle Teile sind verbunden")   # i18n
	return s


## Drag share of each part (0..1, relative to the draggiest part) for the drag view.
func drag_shares() -> Dictionary:
	var out := {}
	var mx := 0.0001
	for p in design.parts:
		var d := PartGeo.drag(p)
		var dd := DB.part(p.id)
		if dd.has("gear") and dd.gear.retract:
			d = 0.0
		out[p.uid] = d
		mx = maxf(mx, d)
	for k in out:
		out[k] = out[k] / mx
	return out
