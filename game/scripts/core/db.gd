extends Node
## Loads every data file from res://data. Nothing about parts, cargo, missions, research or
## islands is hard-coded in scripts: they all read from here.

var parts := {}          # id -> Dictionary
var part_order: Array = []
var cargo := {}          # id -> Dictionary
var mission_types := {}  # id -> Dictionary
var research := {}       # id -> Dictionary
var research_order: Array = []
var islands := {}        # id -> Dictionary
var airports := {}       # id -> Dictionary (with island_id)
var discoveries: Array = []
var story := {}
var challenges: Array = []
var lexicon: Array = []
var tutorial: Array = []
var tips := {}
var presets := {}        # preset blueprints by id
var world := {}


func _ready() -> void:
	reload()


func reload() -> void:
	parts.clear(); part_order.clear()
	for p in _load("parts.json"):
		parts[p.id] = p
		part_order.append(p.id)
	cargo.clear()
	for c in _load("cargo.json"):
		cargo[c.id] = c
	mission_types.clear()
	for m in _load("missions.json"):
		mission_types[m.id] = m
	research.clear(); research_order.clear()
	for r in _load("research.json"):
		research[r.id] = r
		research_order.append(r.id)
	world = _load("world.json")
	islands.clear(); airports.clear()
	for isl in world.islands:
		islands[isl.id] = isl
		for ap in isl.get("airports", []):
			ap["island"] = isl.id
			airports[ap.id] = ap
	discoveries = world.get("discoveries", [])
	story = _load("story.json")
	challenges = _load("challenges.json")
	lexicon = _load("lexicon.json")
	var t: Dictionary = _load("tutorial.json")
	tutorial = t.steps
	tips = t.tips
	presets.clear()
	for b in _load("presets.json"):
		presets[b.id] = b


func _load(file: String) -> Variant:
	var path := "res://data/" + file
	var f := FileAccess.open(path, FileAccess.READ)
	if f == null:
		push_error("Datei fehlt: " + path)
		return []
	var data = JSON.parse_string(f.get_as_text())
	if data == null:
		push_error("JSON-Fehler in " + path)
		return []
	return data


func part(id: String) -> Dictionary:
	return parts.get(id, {})


func airport(id: String) -> Dictionary:
	return airports.get(id, {})


func airport_pos(id: String) -> Vector3:
	var ap := airport(id)
	if ap.is_empty():
		return Vector3.ZERO
	return Vector3(ap.pos[0], ap.get("elev", 0.0), ap.pos[1])


func island_of(airport_id: String) -> Dictionary:
	return islands.get(airport(airport_id).get("island", ""), {})


func airport_ids() -> Array:
	return airports.keys()
