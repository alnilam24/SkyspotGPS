class_name Research
## Research tree logic. Nodes live in data/research.json:
## {id, name, branch, desc, cost_fp, cost_money, requires:[ids], parts:[ids], flags:[...], islands:[...]}


static func state(id: String) -> String:
	## "done" / "available" / "locked"
	if GameState.research_done.has(id):
		return "done"
	var r: Dictionary = DB.research.get(id, {})
	for req in r.get("requires", []):
		if not GameState.research_done.has(req):
			return "locked"
	return "available"


static func can_unlock(id: String) -> bool:
	if state(id) != "available":
		return false
	var r: Dictionary = DB.research[id]
	return GameState.fp >= int(r.get("cost_fp", 0)) and GameState.can_afford(int(r.get("cost_money", 0)))


static func unlock(id: String) -> bool:
	if not can_unlock(id):
		return false
	var r: Dictionary = DB.research[id]
	GameState.fp -= int(r.get("cost_fp", 0))
	GameState.spend(int(r.get("cost_money", 0)))
	EventBus.fp_changed.emit(GameState.fp)
	apply(id)
	EventBus.research_unlocked.emit(id)
	return true


## Apply the effects of a node without paying (start nodes, creative mode, tests).
static func apply(id: String) -> void:
	var r: Dictionary = DB.research.get(id, {})
	if r.is_empty():
		return
	GameState.research_done[id] = true
	for p in r.get("parts", []):
		GameState.unlocked_parts[p] = true
	for f in r.get("flags", []):
		GameState.flags[f] = true
	for i in r.get("islands", []):
		GameState.islands_unlocked[i] = true


## Which research node unlocks a part (for the "unlock in research" hint).
static func node_for_part(part_id: String) -> String:
	for id in DB.research_order:
		if part_id in DB.research[id].get("parts", []):
			return id
	return ""


static func branches() -> Array:
	var b: Array = []
	for id in DB.research_order:
		var br: String = DB.research[id].branch
		if not br in b:
			b.append(br)
	return b
