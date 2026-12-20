class_name AircraftDesign
extends RefCounted
## Pure data: the list of placed parts. No physics, no meshes.

const MAX_PARTS := 150
const CODE_PREFIX := "WW1:"

var name := "Neues Flugzeug"
var parts: Array = []      # Array of placed-part dictionaries (see PartGeo)
var next_uid := 1


func clear() -> void:
	parts.clear()
	next_uid = 1


func add(id: String, pos: Vector3, rot: Quaternion = Quaternion.IDENTITY, mir := false, color := "", params := {}) -> Dictionary:
	var p := {
		"uid": next_uid,
		"id": id,
		"pos": [snappedf(pos.x, 0.001), snappedf(pos.y, 0.001), snappedf(pos.z, 0.001)],
		"rot": [rot.x, rot.y, rot.z, rot.w],
		"mir": mir,
		"color": color,
		"params": params.duplicate(),
	}
	next_uid += 1
	parts.append(p)
	return p


func add_dict(p: Dictionary) -> Dictionary:
	var c := p.duplicate(true)
	c.uid = next_uid
	next_uid += 1
	parts.append(c)
	return c


func find(uid: int) -> Dictionary:
	for p in parts:
		if p.uid == uid:
			return p
	return {}


func remove(uid: int) -> void:
	for i in parts.size():
		if parts[i].uid == uid:
			parts.remove_at(i)
			return


func count() -> int:
	return parts.size()


func has_category(cat: String) -> bool:
	for p in parts:
		if DB.part(p.id).get("cat", "") == cat:
			return true
	return false


func cockpit() -> Dictionary:
	for p in parts:
		if DB.part(p.id).get("cat", "") == "cockpit":
			return p
	return {}


func total_price() -> int:
	var s := 0
	for p in parts:
		s += PartGeo.price(p)
	return s


func part_counts() -> Dictionary:
	var c := {}
	for p in parts:
		c[p.id] = c.get(p.id, 0) + 1
	return c


func to_dict() -> Dictionary:
	return {"name": name, "parts": parts.duplicate(true), "next_uid": next_uid}


static func from_dict(d: Dictionary) -> AircraftDesign:
	var a := AircraftDesign.new()
	a.name = d.get("name", "Flugzeug")
	a.parts = []
	for p in d.get("parts", []):
		if DB.parts.has(p.get("id", "")):
			var c: Dictionary = p.duplicate(true)
			c.uid = int(c.uid)
			a.parts.append(c)
	a.next_uid = int(d.get("next_uid", 1))
	for p in a.parts:
		a.next_uid = maxi(a.next_uid, p.uid + 1)
	return a


func duplicate_design() -> AircraftDesign:
	return AircraftDesign.from_dict(to_dict())


## Compact text code to share blueprints (compressed JSON in base64).
func to_code() -> String:
	var compact: Array = []
	for p in parts:
		compact.append([p.id, _r(p.pos), _r(p.rot), 1 if p.get("mir", false) else 0, p.get("color", ""), p.get("params", {})])
	var json := JSON.stringify({"n": name, "p": compact})
	var raw := json.to_utf8_buffer()
	var packed := raw.compress(FileAccess.COMPRESSION_DEFLATE)
	return CODE_PREFIX + str(raw.size()) + ":" + Marshalls.raw_to_base64(packed)


static func from_code(code: String) -> AircraftDesign:
	code = code.strip_edges()
	if not code.begins_with(CODE_PREFIX):
		return null
	var rest := code.substr(CODE_PREFIX.length())
	var sep := rest.find(":")
	if sep < 0:
		return null
	var size := rest.substr(0, sep).to_int()
	var packed := Marshalls.base64_to_raw(rest.substr(sep + 1))
	if packed.is_empty() or size <= 0 or size > 2_000_000:
		return null
	var raw := packed.decompress(size, FileAccess.COMPRESSION_DEFLATE)
	var d = JSON.parse_string(raw.get_string_from_utf8())
	if typeof(d) != TYPE_DICTIONARY:
		return null
	var a := AircraftDesign.new()
	a.name = str(d.get("n", "Geteiltes Flugzeug"))
	for e in d.get("p", []):
		if typeof(e) != TYPE_ARRAY or e.size() < 6 or not DB.parts.has(str(e[0])):
			continue
		var p := {"uid": a.next_uid, "id": str(e[0]), "pos": e[1], "rot": e[2], "mir": int(e[3]) == 1, "color": str(e[4]), "params": e[5]}
		a.next_uid += 1
		a.parts.append(p)
		if a.parts.size() >= MAX_PARTS:
			break
	return a


static func _r(arr: Array) -> Array:
	var o: Array = []
	for v in arr:
		o.append(snappedf(float(v), 0.0001))
	return o
