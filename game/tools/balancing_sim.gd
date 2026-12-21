extends Node
## Headless balancing simulation: typical planes against the generated mission boards of each
## campaign stage. Prints feasibility, profit per minute and research points per minute.
##   cd game && godot --headless --path . res://tools/balancing_sim.tscn
## Flight time per leg = distance / cruise speed + 75 s for taxi, take-off and landing.
## Multi-trip missions fly back empty. Profit = reward incl. an average 2-star bonus − fuel.

const STAGES := [
	["1 Startinseln", ["home", "lighthouse", "fishing"]],
	["2 + Tannenkamm", ["home", "lighthouse", "fishing", "forest"]],
	["3 + Sandglut", ["home", "lighthouse", "fishing", "forest", "desert", "platform"]],
	["4 + Frostzinne", ["home", "lighthouse", "fishing", "forest", "desert", "platform", "snow"]],
	["5 + Glutkrone", ["home", "lighthouse", "fishing", "forest", "desert", "platform", "snow", "volcano"]],
]
const DAYS := 12
const OVERHEAD := 75.0


func _ready() -> void:
	await get_tree().process_frame
	var lines: Array = []
	lines.append("Wolkenwerkstatt – Balancing (%d Tage je Stufe, alle Bretter)" % DAYS)
	lines.append("%-16s %-14s %7s %8s %8s %8s %7s  %s" % ["Stufe", "Flugzeug", "machbar", "T/min", "Median", "FP/min", "Min/A.", "häufigster Grund"])
	for st in STAGES:
		for pid in DB.presets:
			lines.append(_run(st[0], st[1], pid))
	lines.append("")
	lines.append("Ziel laut Vorgabe: Geld knapp, aber nie frustrierend – etwa 60–200 T/min mit dem Startflugzeug,")
	lines.append("steigend mit besseren Flugzeugen; mindestens die Hälfte der Aufträge sollte machbar sein.")
	for l in lines:
		print(l)
	get_tree().quit()


func _run(stage: String, islands: Array, preset_id: String) -> String:
	GameState.new_game("campaign")
	GameState.islands_unlocked.clear()
	for i in islands:
		GameState.islands_unlocked[i] = true
	var design := AircraftDesign.from_dict(DB.presets[preset_id].design)
	var stats := AircraftStats.compute(design)
	var profits: Array = []
	var fp_rate := 0.0
	var minutes := 0.0
	var total := 0
	var reasons := {}
	for day in range(1, DAYS + 1):
		for ap_id in DB.airport_ids():
			if not MissionManager.airport_available(ap_id):
				continue
			if DB.airport(ap_id).surface == "water" and not stats.has_float:
				continue
			for m in MissionManager.generate(ap_id, day):
				total += 1
				var r := evaluate(m, design, stats)
				if r.has("why"):
					reasons[r.why] = int(reasons.get(r.why, 0)) + 1
					continue
				profits.append(r.profit / r.minutes)
				fp_rate += float(m.fp) / r.minutes
				minutes += r.minutes
	var ok := profits.size()
	profits.sort()
	var avg := 0.0
	for p in profits:
		avg += p
	avg = avg / maxf(ok, 1)
	var med: float = profits[ok / 2] if ok > 0 else 0.0
	var top := ""
	var best := 0
	for k in reasons:
		if int(reasons[k]) > best:
			best = int(reasons[k])
			top = "%s (%d)" % [k, best]
	return "%-16s %-14s %6d%% %8.0f %8.0f %8.2f %7.1f  %s" % [stage, DB.presets[preset_id].name, roundi(100.0 * ok / maxf(total, 1)), avg, med, fp_rate / maxf(ok, 1), minutes / maxf(ok, 1), top]


## One mission with one plane: {profit, minutes} or {why}.
static func evaluate(m: Dictionary, design: AircraftDesign, stats: Dictionary) -> Dictionary:
	if float(stats.v_cruise) <= 0.0:
		return {"why": "fliegt nicht"}
	var dist := float(m.distance)
	if dist > float(stats.range_km) * 1000.0 * 0.9:
		return {"why": "Reichweite"}
	var per_trip := 1
	var units := 1
	if m.cargo != "":
		var hold: Array = []
		per_trip = CargoLogic.auto_load(design, hold, m.cargo, int(m.units), 0)
		if per_trip <= 0:
			return {"why": "Fracht passt nicht"}
		units = int(m.units)
		var loaded := AircraftStats.compute(design, {"cargo": CargoLogic.mass_points(design, hold)})
		for ap_id in [m.from, MissionManager.current_destination(m)]:
			if ap_id == "":
				continue
			var ap := DB.airport(ap_id)
			if ap.surface == "water" and not stats.has_float:
				return {"why": "Wasserpiste"}
			var a := maxf(loaded.thrust * 0.75 / maxf(loaded.mass, 1.0) - 0.3, 0.05)
			var roll: float = loaded.v_takeoff * loaded.v_takeoff / (2.0 * a)
			if roll > float(ap.length) * 0.9:
				return {"why": "Piste zu kurz"}
	if m.type in ["weather", "drop"]:
		if (m.type == "weather" and not stats.has_weather) or (m.type == "drop" and not stats.has_drop):
			return {"why": "Spezialteil fehlt"}
	var trips := ceili(float(units) / per_trip)
	var leg: float = dist / float(stats.v_cruise) + OVERHEAD
	if float(m.time_limit) > 0.0 and leg - OVERHEAD * 0.5 > float(m.time_limit):
		return {"why": "Zeitlimit"}
	var seconds: float = trips * leg + (trips - 1) * leg
	var litres: float = float(stats.flow_cruise) * (seconds - (2 * trips - 1) * OVERHEAD * 0.6)
	var cost: float = litres * Economy.fuel_price(m.from)
	var reward := float(m.reward) * 1.15
	return {"profit": reward - cost, "minutes": seconds / 60.0}
