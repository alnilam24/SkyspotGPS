extends Node
## All persistent progress of one save game. Logic lives in Economy / MissionManager / Research;
## this node only holds and changes the data.

const START_MONEY := 2200
const START_AIRPORT := "ap_home"

var mode := "campaign"          # campaign / creative / challenge
var money := START_MONEY
var fp := 0
var unlocked_parts := {}        # id -> true
var research_done := {}         # id -> true
var flags := {}                 # e.g. brakes, map_range, autopilot, radar
var islands_unlocked := {}      # island id -> true
var current_airport := START_AIRPORT
var day := 1
var time_of_day := 9.0          # hours
var design := AircraftDesign.new()
var blueprints: Array = []      # {name, design, thumb}
var cargo_hold: Array = []      # loaded cargo items
var missions_active: Array = []
var boards := {}                # airport -> {day, missions}
var story := {"chapter": 0, "done": {}, "seen": {}}
var discovered := {}
var best_times := {}            # challenge id -> Array of {name, time}
var stats := {"flights": 0, "deliveries": 0, "km": 0.0, "crashes": 0, "stars": 0}
var tutorial := {"step": 0, "done": false, "tips": {}}
var fuel := 0.0                 # litres in the current aircraft
var battery := 0.0
var lost_parts: Array = []      # placed-part dicts broken off in flight (need repair)
var trade_stock := {}           # airport -> {good -> amount} (for prices)
var weather_seed := 1
var mission_uid := 1
var creative_time := -1.0       # creative mode override for time of day (-1 = running)
var creative_weather := ""      # creative override
var challenge := {}             # running challenge definition


func _ready() -> void:
	# story progress follows gameplay events (here, so it also works without the main scene)
	EventBus.landed.connect(func(ap, _s): Story.on_landed(ap))
	EventBus.mission_completed.connect(func(m, _st, _r): Story.on_mission_completed(m))
	EventBus.research_unlocked.connect(func(_id): Story.check())
	EventBus.landed.connect(func(ap, _s): Tutorial.on_landed(ap))
	EventBus.mission_completed.connect(func(_m, _st, _r): Tutorial.on_mission_completed())
	EventBus.research_unlocked.connect(func(_id): Tutorial.on_research())
	EventBus.tutorial_event.connect(Tutorial.on_event)
	new_game("campaign")


func new_game(m: String) -> void:
	mode = m
	money = START_MONEY
	fp = 0
	unlocked_parts.clear()
	research_done.clear()
	flags.clear()
	islands_unlocked = {"home": true, "lighthouse": true, "fishing": true}
	current_airport = START_AIRPORT
	day = 1
	time_of_day = 9.0
	design = AircraftDesign.new()
	blueprints.clear()
	cargo_hold.clear()
	missions_active.clear()
	boards.clear()
	story = {"chapter": 0, "done": {}, "seen": {}}
	discovered.clear()
	stats = {"flights": 0, "deliveries": 0, "km": 0.0, "crashes": 0, "stars": 0}
	tutorial = {"step": 0, "done": m != "campaign", "tips": {}}
	lost_parts.clear()
	trade_stock.clear()
	weather_seed = randi() % 100000
	mission_uid = 1
	creative_time = -1.0
	creative_weather = ""
	challenge = {}
	for id in DB.part_order:
		if DB.part(id).get("start", false) or m == "creative":
			unlocked_parts[id] = true
	for id in DB.research_order:
		var r: Dictionary = DB.research[id]
		if r.get("cost_fp", 0) == 0 and r.get("requires", []).is_empty():
			Research.apply(id)
	if m == "challenge":
		for isl in DB.islands:
			islands_unlocked[isl] = true
		for id in DB.part_order:
			unlocked_parts[id] = true
	if m == "creative":
		money = 99_999_999
		for isl in DB.islands:
			islands_unlocked[isl] = true
		for id in DB.research_order:
			Research.apply(id)
	var preset: Dictionary = DB.presets.get("starter", {})
	if not preset.is_empty():
		design = AircraftDesign.from_dict(preset.design)
	fuel = 0.0
	battery = 0.0
	refuel_free()
	Story.start()


func is_creative() -> bool:
	return mode == "creative"


func has_flag(f: String) -> bool:
	return flags.get(f, false)


func is_unlocked(part_id: String) -> bool:
	return is_creative() or unlocked_parts.has(part_id)


func add_money(amount: int) -> void:
	if is_creative():
		return
	money += amount
	EventBus.money_changed.emit(money)


func can_afford(amount: int) -> bool:
	return is_creative() or money >= amount


func spend(amount: int) -> bool:
	if is_creative():
		return true
	if money < amount:
		return false
	money -= amount
	EventBus.money_changed.emit(money)
	return true


func add_fp(amount: int) -> void:
	fp += amount
	EventBus.fp_changed.emit(fp)


func next_mission_uid() -> int:
	mission_uid += 1
	return mission_uid


## Fill tanks without paying (new game / creative / test flights).
func refuel_free() -> void:
	var s := AircraftStats.compute(design, {"fuel_frac": 1.0})
	fuel = s.fuel
	battery = s.battery


func fuel_capacity() -> float:
	var c := 0.0
	for p in design.parts:
		c += PartGeo.fuel(p)
	return c


func battery_capacity() -> float:
	var c := 0.0
	for p in design.parts:
		c += PartGeo.battery(p)
	return c


func clamp_fuel() -> void:
	fuel = clampf(fuel, 0.0, fuel_capacity())
	battery = clampf(battery, 0.0, battery_capacity())


func advance_time(hours: float) -> void:
	time_of_day += hours
	while time_of_day >= 24.0:
		time_of_day -= 24.0
		day += 1


func to_dict() -> Dictionary:
	return {
		"version": 1, "mode": mode, "money": money, "fp": fp,
		"unlocked_parts": unlocked_parts.keys(), "research_done": research_done.keys(),
		"flags": flags, "islands_unlocked": islands_unlocked.keys(),
		"current_airport": current_airport, "day": day, "time_of_day": time_of_day,
		"design": design.to_dict(), "blueprints": blueprints, "cargo_hold": cargo_hold,
		"missions_active": missions_active, "boards": boards, "story": story,
		"discovered": discovered.keys(), "best_times": best_times, "stats": stats,
		"tutorial": tutorial, "fuel": fuel, "battery": battery, "lost_parts": lost_parts,
		"trade_stock": trade_stock, "weather_seed": weather_seed, "mission_uid": mission_uid,
	}


func from_dict(d: Dictionary) -> void:
	mode = d.get("mode", "campaign")
	money = int(d.get("money", START_MONEY))
	fp = int(d.get("fp", 0))
	unlocked_parts = _to_set(d.get("unlocked_parts", []))
	research_done = _to_set(d.get("research_done", []))
	flags = d.get("flags", {})
	islands_unlocked = _to_set(d.get("islands_unlocked", ["home"]))
	current_airport = d.get("current_airport", START_AIRPORT)
	if not DB.airports.has(current_airport):
		current_airport = START_AIRPORT
	day = int(d.get("day", 1))
	time_of_day = float(d.get("time_of_day", 9.0))
	design = AircraftDesign.from_dict(d.get("design", {}))
	blueprints = d.get("blueprints", [])
	cargo_hold = d.get("cargo_hold", [])
	missions_active = d.get("missions_active", [])
	for m in missions_active:
		m.uid = int(m.uid)
	boards = d.get("boards", {})
	story = d.get("story", {"chapter": 0, "done": {}, "seen": {}})
	Story.ensure_fields()
	discovered = _to_set(d.get("discovered", []))
	best_times = d.get("best_times", {})
	stats = d.get("stats", stats)
	tutorial = d.get("tutorial", tutorial)
	tutorial.step = int(tutorial.step)
	fuel = float(d.get("fuel", 0.0))
	battery = float(d.get("battery", 0.0))
	lost_parts = d.get("lost_parts", [])
	trade_stock = d.get("trade_stock", {})
	weather_seed = int(d.get("weather_seed", 1))
	mission_uid = int(d.get("mission_uid", 1))
	clamp_fuel()
	EventBus.money_changed.emit(money)
	EventBus.fp_changed.emit(fp)


static func _to_set(arr: Array) -> Dictionary:
	var o := {}
	for a in arr:
		o[a] = true
	return o
