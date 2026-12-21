class_name MissionManager
## Generates mission boards, accepts missions, rates and pays deliveries.
## Missions are plain dictionaries stored in GameState.missions_active / boards.

const MAX_ACTIVE := 4
const BOARD_SIZE := 5
## Global reward factor, tuned with tools/balancing_sim.tscn (target 60–200 T/min early on).
const REWARD_SCALE := 1.3


static func airport_available(ap_id: String) -> bool:
	var ap := DB.airport(ap_id)
	if ap.is_empty():
		return false
	return GameState.islands_unlocked.has(ap.island)


static func distance(a: String, b: String) -> float:
	var pa := DB.airport_pos(a)
	var pb := DB.airport_pos(b)
	return Vector2(pa.x, pa.z).distance_to(Vector2(pb.x, pb.z))


## Board for an airport, regenerated every day.
static func board(ap_id: String) -> Array:
	var b: Dictionary = GameState.boards.get(ap_id, {})
	if int(b.get("day", -1)) != GameState.day:
		b = {"day": GameState.day, "missions": generate(ap_id, GameState.day)}
		GameState.boards[ap_id] = b
	return b.missions


static func generate(ap_id: String, day: int) -> Array:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash("%s-%d-%d" % [ap_id, day, GameState.weather_seed])
	var dests: Array = []
	var floats := GameState.is_unlocked("gear_float")
	for id in DB.airport_ids():
		if id != ap_id and airport_available(id):
			# water strips only once floats are researched – otherwise the job is impossible
			if DB.airport(id).surface == "water" and not floats:
				continue
			dests.append(id)
	if dests.is_empty():
		return []
	var types: Array = []
	for id in DB.mission_types:
		var t: Dictionary = DB.mission_types[id]
		var req: String = t.get("requires_research", "")
		if req != "" and not GameState.research_done.has(req) and not GameState.is_creative():
			continue
		if id == "passenger" and not (GameState.is_unlocked("ck_double") or GameState.is_unlocked("ck_freighter")):
			continue
		for i in int(t.get("weight", 1)):
			types.append(id)
	var out: Array = []
	for i in BOARD_SIZE:
		var t: Dictionary = DB.mission_types[types[rng.randi() % types.size()]]
		var m := make(t, ap_id, dests, rng)
		if not m.is_empty():
			out.append(m)
	return out


static func make(t: Dictionary, from: String, dests: Array, rng: RandomNumberGenerator) -> Dictionary:
	var to: String = dests[rng.randi() % dests.size()]
	var cargo_id := ""
	if not t.cargo.is_empty():
		cargo_id = t.cargo[rng.randi() % t.cargo.size()]
	var units := rng.randi_range(int(t.units[0]), int(t.units[1]))
	if cargo_id != "" and DB.cargo[cargo_id].cat == "bulky":
		units = maxi(1, units / 2)
	return build(t, from, to, cargo_id, units, rng, dests)


## A story mission from its fixed description in story.json (see Story).
static func build_story(spec: Dictionary, goal_id: String) -> Dictionary:
	var t: Dictionary = DB.mission_types[spec.get("type", "delivery")]
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(goal_id)
	var m := build(t, spec.from, spec.get("to", ""), spec.get("cargo", ""), int(spec.get("units", 1)), rng)
	if spec.has("target"):
		var p: Array = spec.target
		m.target.pos = p
		var fp := DB.airport_pos(spec.from)
		m.distance = Vector2(p[0], p[2]).distance_to(Vector2(fp.x, fp.z))
	m.name = spec.get("name", m.name)
	m.story = goal_id
	m["who"] = spec.get("who", "")
	m.reward = int(m.reward) + int(spec.get("bonus", 0))
	m.fp = int(m.fp) + int(spec.get("fp_bonus", 0))
	return m


static func build(t: Dictionary, from: String, to: String, cargo_id: String, units: int, rng: RandomNumberGenerator, dests: Array = []) -> Dictionary:
	var m := {
		"uid": GameState.next_mission_uid(), "type": t.id, "name": t.name, "cargo": cargo_id, "units": units,
		"delivered": 0, "from": from, "to": to, "stops": [], "reward": 0, "fp": int(t.fp),
		"time_limit": 0.0, "partial": t.get("partial", false), "story": "", "target": {}, "par": 0.0,
	}
	var dist := distance(from, to)
	match t.id:
		"hopping":
			var n := rng.randi_range(int(t.stops[0]), int(t.stops[1]))
			var pool := dests.duplicate() if not dests.is_empty() else [to]
			var stops: Array = []
			var last := from
			dist = 0.0
			for i in n:
				if pool.is_empty():
					break
				var s: String = pool[rng.randi() % pool.size()]
				pool.erase(s)
				stops.append({"airport": s, "units": units, "done": false})
				dist += distance(last, s)
				last = s
			m.stops = stops
			m.to = stops[-1].airport
			m.units = units * stops.size()
		"weather":
			var pts := _weather_points()
			var p: Array = pts[rng.randi() % pts.size()]
			m.target = {"pos": p, "radius": 180.0, "alt_tol": 35.0, "hold": float(t.get("hold", 12))}
			m.to = ""
			dist = Vector2(p[0], p[2]).distance_to(Vector2(DB.airport_pos(from).x, DB.airport_pos(from).z))
		"drop":
			var fires := _drop_points()
			var p2: Array = fires[rng.randi() % fires.size()]
			m.target = {"pos": p2, "radius": 70.0}
			m.to = ""
			dist = Vector2(p2[0], p2[2]).distance_to(Vector2(DB.airport_pos(from).x, DB.airport_pos(from).z))
	m["distance"] = dist
	var c: Dictionary = DB.cargo.get(cargo_id, {"value": 0, "kg": 0, "perish": 1.0})
	var km := dist / 1000.0
	m.reward = int(round((float(t.base) + float(t.per_unit_km) * m.units * km + float(c.get("value", 0)) * m.units * 0.5) * REWARD_SCALE / 10.0) * 10)
	m.fp = int(t.fp) + int(km / 3.0)
	if t.get("timed", false):
		m.time_limit = roundf(dist / 38.0 * float(c.get("perish", 1.0)) + 50.0)
	m.par = dist / 32.0 + 70.0
	return m


static func _weather_points() -> Array:
	var pts: Array = []
	for isl in DB.islands.values():
		if not GameState.islands_unlocked.has(isl.id):
			continue
		var c: Array = isl.center
		var h := 150.0 + float(isl.height) * 0.9
		pts.append([c[0] + float(isl.radius) * 0.3, h, c[1] - float(isl.radius) * 0.2])
	for f in DB.islands.get("snow", {}).get("features", []):
		if f.type == "weather_station" and GameState.islands_unlocked.has("snow"):
			pts.append([f.pos[0], 560.0, f.pos[1]])
	return pts


static func _drop_points() -> Array:
	var pts: Array = []
	for isl in DB.islands.values():
		if not GameState.islands_unlocked.has(isl.id) or isl.biome in ["sea", "rock"]:
			continue
		var c: Array = isl.center
		pts.append([c[0] - float(isl.radius) * 0.35, 0.0, c[1] + float(isl.radius) * 0.25])
	return pts


## Human readable recommendation for the board.
static func recommendation(m: Dictionary) -> String:
	var parts: Array = []
	if m.cargo != "":
		var c: Dictionary = DB.cargo[m.cargo]
		if c.cat == "passenger":
			parts.append(TranslationServer.translate("%d Sitzplätze") % int(m.units))
		else:
			parts.append(TranslationServer.translate("Frachtraum ca. %d Einheiten, %d kg") % [int(ceil(float(c.vol) * m.units)), int(float(c.kg) * m.units)])
			if c.has("min_bay"):
				parts.append(TranslationServer.translate("Laderaum ab %d Einheiten") % int(c.min_bay))
	parts.append(TranslationServer.translate("Reichweite ≥ %.1f km") % (float(m.distance) * 1.25 / 1000.0))
	var ap := DB.airport(m.to)
	if not ap.is_empty():
		match ap.surface:
			"water": parts.append(TranslationServer.translate("Wasserlandung: Schwimmer nötig"))
			"snow": parts.append(TranslationServer.translate("Schneepiste: Kufen empfohlen"))
		parts.append(TranslationServer.translate("Piste %d m") % int(ap.length))
	if m.type == "weather":
		parts.append(TranslationServer.translate("Wetterinstrument nötig"))
	if m.type == "drop":
		parts.append(TranslationServer.translate("Abwurfluke nötig"))
	return ", ".join(parts)


static func accept(m: Dictionary) -> bool:
	if GameState.missions_active.size() >= MAX_ACTIVE:
		return false
	GameState.missions_active.append(m)
	for b in GameState.boards.values():
		b.missions.erase(m)
	if str(m.get("story", "")) != "":
		GameState.story.get("offers", {}).erase(m.story)
	EventBus.mission_accepted.emit(m)
	return true


static func abandon(uid: int) -> void:
	for i in GameState.missions_active.size():
		var m: Dictionary = GameState.missions_active[i]
		if int(m.uid) == uid:
			GameState.missions_active.remove_at(i)
			for j in range(GameState.cargo_hold.size() - 1, -1, -1):
				if int(GameState.cargo_hold[j].mission) == uid:
					GameState.cargo_hold.remove_at(j)
			EventBus.mission_failed.emit(m, "abgebrochen")
			return


static func find_active(uid: int) -> Dictionary:
	for m in GameState.missions_active:
		if int(m.uid) == uid:
			return m
	return {}


## Units of a mission's cargo still waiting to be loaded at `ap_id`.
static func pending_units(m: Dictionary, ap_id: String) -> int:
	if m.cargo == "" or m.from != ap_id:
		return 0
	var in_hold := 0
	for it in GameState.cargo_hold:
		if int(it.mission) == int(m.uid):
			in_hold += int(it.units)
	return maxi(0, int(m.units) - int(m.delivered) - in_hold)


static func current_destination(m: Dictionary) -> String:
	if not m.stops.is_empty():
		for s in m.stops:
			if not s.done:
				return s.airport
	return m.to


## Stars: 1 for delivery, +1 time/par, +1 landing & cargo condition.
static func rate(m: Dictionary, items: Array, sink_rate: float) -> int:
	var stars := 1
	var fast := true
	var pristine := true
	for it in items:
		if float(m.time_limit) > 0.0:
			if float(it.time_left) < float(m.time_limit) * 0.3:
				fast = false
		elif float(it.age) > float(m.par):
			fast = false
		if it.damaged or float(it.comfort) < 70.0:
			pristine = false
	if fast:
		stars += 1
	if pristine and sink_rate < 2.2:
		stars += 1
	return stars


## Deliver everything in the hold destined for this airport. Returns list of results:
## {mission, units, money, fp, stars, done, failed, reason}
static func deliver_at(ap_id: String, sink_rate: float) -> Array:
	var results: Array = []
	for m in GameState.missions_active.duplicate():
		if m.cargo == "":
			continue
		var dest := current_destination(m)
		if dest != ap_id:
			continue
		var items: Array = []
		var units := 0
		for i in range(GameState.cargo_hold.size() - 1, -1, -1):
			var it: Dictionary = GameState.cargo_hold[i]
			if int(it.mission) == int(m.uid):
				items.append(it)
		if items.is_empty():
			continue
		var res := {"mission": m, "units": 0, "money": 0, "fp": 0, "stars": 0, "done": false, "failed": false, "reason": ""}
		var c: Dictionary = DB.cargo[m.cargo]
		var good_units := 0
		var need := int(m.units) - int(m.delivered)
		if not m.stops.is_empty():
			for s in m.stops:
				if not s.done:
					need = int(s.units)
					break
		for it in items:
			var take := mini(int(it.units), need - units)
			if take <= 0:
				break
			var spoiled: bool = float(m.time_limit) > 0.0 and float(it.time_left) < 0.0
			if spoiled:
				res.failed = true
				res.reason = TranslationServer.translate("%s ist verdorben") % TranslationServer.translate(c.name)
			elif it.damaged:
				res.reason = TranslationServer.translate("Ein Teil der Fracht ist beschädigt")
				if c.cat == "fragile" or c.cat == "flammable":
					res.failed = true
				else:
					good_units += take
			else:
				good_units += take
			units += take
			it.units = int(it.units) - take
			if int(it.units) <= 0:
				GameState.cargo_hold.erase(it)
		res.units = units
		if res.failed:
			GameState.missions_active.erase(m)
			for j in range(GameState.cargo_hold.size() - 1, -1, -1):
				if int(GameState.cargo_hold[j].mission) == int(m.uid):
					GameState.cargo_hold.remove_at(j)
			EventBus.mission_failed.emit(m, res.reason)
			results.append(res)
			continue
		var unit_pay := float(m.reward) / maxf(float(m.units), 1.0)
		m.delivered = int(m.delivered) + units
		var pay := int(round(unit_pay * good_units * (0.85 if m.partial else 1.0)))
		if not m.stops.is_empty():
			for s in m.stops:
				if not s.done:
					s.done = true
					break
		var finished: bool = int(m.delivered) >= int(m.units)
		if finished:
			res.done = true
			res.stars = rate(m, items, sink_rate)
			var bonus := 0
			if m.partial:
				bonus += int(round(float(m.reward) * 0.15))
			bonus += int(round(float(m.reward) * 0.15 * (res.stars - 1)))
			pay += bonus
			res.fp = int(m.fp) + res.stars - 1
			GameState.missions_active.erase(m)
			GameState.stats.deliveries = int(GameState.stats.deliveries) + 1
			GameState.stats.stars = int(GameState.stats.stars) + res.stars
		res.money = pay
		GameState.add_money(pay)
		GameState.add_fp(res.fp)
		if finished:
			EventBus.mission_completed.emit(m, res.stars, {"money": pay, "fp": res.fp})
		results.append(res)
	return results


## Weather / drop missions finish in the air.
static func complete_air_mission(m: Dictionary, quality: float) -> Dictionary:
	var stars := 1 + int(quality > 0.5) + int(quality > 0.85)
	var pay := int(m.reward) + int(round(float(m.reward) * 0.15 * (stars - 1)))
	var fpv := int(m.fp) + stars - 1
	GameState.missions_active.erase(m)
	for j in range(GameState.cargo_hold.size() - 1, -1, -1):
		if int(GameState.cargo_hold[j].mission) == int(m.uid):
			GameState.cargo_hold.remove_at(j)
	GameState.add_money(pay)
	GameState.add_fp(fpv)
	GameState.stats.deliveries = int(GameState.stats.deliveries) + 1
	GameState.stats.stars = int(GameState.stats.stars) + stars
	EventBus.mission_completed.emit(m, stars, {"money": pay, "fp": fpv})
	return {"mission": m, "stars": stars, "money": pay, "fp": fpv}


static func fail(m: Dictionary, reason: String) -> void:
	GameState.missions_active.erase(m)
	for j in range(GameState.cargo_hold.size() - 1, -1, -1):
		if int(GameState.cargo_hold[j].mission) == int(m.uid):
			GameState.cargo_hold.remove_at(j)
	EventBus.mission_failed.emit(m, reason)
