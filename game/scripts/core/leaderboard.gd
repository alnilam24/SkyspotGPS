class_name Leaderboard
## Local best times for challenges, kept in their own file so they survive new games.

const PATH := "user://bestenliste.json"
const KEEP := 10

static var _data := {}
static var _loaded := false


static func _ensure() -> void:
	if _loaded:
		return
	_loaded = true
	_data = {}
	if FileAccess.file_exists(PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(PATH))
		if typeof(d) == TYPE_DICTIONARY:
			_data = d


static func entries(challenge_id: String) -> Array:
	_ensure()
	return _data.get(challenge_id, [])


static func best(challenge_id: String) -> float:
	var e := entries(challenge_id)
	return float(e[0].time) if not e.is_empty() else INF


## Adds a time, returns its place (1-based) or 0 if it did not make the list.
static func submit(challenge_id: String, pilot: String, time: float, plane: String) -> int:
	_ensure()
	var e: Array = _data.get(challenge_id, [])
	var entry := {"name": pilot.strip_edges().left(16) if pilot.strip_edges() != "" else "Pilot", "time": snappedf(time, 0.01), "plane": plane, "date": Time.get_date_string_from_system()}
	e.append(entry)
	e.sort_custom(func(a, b): return float(a.time) < float(b.time))
	if e.size() > KEEP:
		e.resize(KEEP)
	_data[challenge_id] = e
	_save()
	var place := e.find(entry)
	return place + 1 if place >= 0 else 0


## 3 = gold, 2 = silver, 1 = bronze, 0 = none
static func medal(ch: Dictionary, time: float) -> int:
	var m: Array = ch.get("medals", [])
	for i in m.size():
		if time <= float(m[i]):
			return 3 - i
	return 0


static func medal_name(n: int) -> String:
	return ["", "Bronze", "Silber", "Gold"][clampi(n, 0, 3)]   # i18n


static func clear_all() -> void:
	_data = {}
	_loaded = true
	_save()


static func _save() -> void:
	var f := FileAccess.open(PATH, FileAccess.WRITE)
	if f:
		f.store_string(JSON.stringify(_data))
		f.close()
