extends Node3D
## One flight: spawns the aircraft at an airport, runs input, camera, HUD and all in-flight
## gameplay (cargo timers, fragile cargo, passengers, weather/drop missions, discoveries).

signal open_station(airport_id: String)
signal open_pause()
signal open_map()
signal crashed(reason: String)
signal test_flight_done()
signal waypoint_reached()

const HUD := preload("res://scripts/ui/hud.gd")
const TouchFlight := preload("res://scripts/ui/touch_flight.gd")
const CameraRig := preload("res://scripts/flight/camera_rig.gd")

var world: World
var aircraft: Aircraft
var cam: Camera3D
var hud: Control
var touch: Control
var test_flight := false
var challenge := {}
var waypoint := Vector3.INF
var paused_input := false
var _stats_cache := {}
var _stats_timer := 0.0
var _landed_at := ""
var _stopped_timer := 0.0
var _weather_hold := {}
var _drops: Array = []
var _drop_results := {}
var _last_day := 0
var _challenge_time := 0.0
var _challenge_done := false
var _prev_ground := true
var _touch_throttle := -1.0
var _was_airborne := false
var _full_throttle_ground := 0.0


func start(w: World, airport_id: String, opts := {}) -> void:
	world = w
	test_flight = opts.get("test_flight", false)
	challenge = opts.get("challenge", {})
	aircraft = Aircraft.new()
	aircraft.world = world
	aircraft.test_flight = test_flight
	aircraft.name = "Aircraft"
	add_child(aircraft)
	var hold: Array = [] if test_flight else GameState.cargo_hold
	aircraft.setup(GameState.design, hold)
	aircraft.crashed.connect(_on_crash)
	aircraft.touched_down.connect(_on_touchdown)
	aircraft.part_broken.connect(func(_u, n):
		EventBus.toast.emit(tr("%s ist abgebrochen!") % tr(n), "bad")
		Tutorial.tip("part_broken"))
	aircraft.gear_damaged.connect(func(why):
		EventBus.toast.emit(why, "bad")
		Tutorial.tip("hard_landing"))
	var air: Dictionary = opts.get("air", {})
	if challenge.has("spawn"):
		_spawn_air(challenge)
	elif not air.is_empty():
		_spawn_air(air)
	else:
		spawn_at(airport_id)
	cam = CameraRig.new()
	add_child(cam)
	cam.make_current()
	cam.set_target(aircraft)
	var layer := CanvasLayer.new()
	layer.layer = 5
	add_child(layer)
	hud = HUD.new()
	layer.add_child(hud)
	if Settings.use_touch():
		touch = TouchFlight.new()
		touch.flight = self
		layer.add_child(touch)
	_last_day = GameState.day
	_refresh_markers()
	GameState.stats.flights = int(GameState.stats.flights) + 1
	EventBus.tutorial_event.emit("flight_started")


func spawn_at(airport_id: String) -> void:
	var ap := DB.airport(airport_id)
	if ap.is_empty():
		ap = DB.airport(GameState.START_AIRPORT)
	var dir := Terrain.runway_dir(ap)
	# fly into the wind if it is clearly against the runway direction
	var w := world.wind_at(Vector3(ap.pos[0], float(ap.elev) + 10.0, ap.pos[1]))
	if w.dot(dir) > 1.5:
		dir = -dir
	var c := Vector3(ap.pos[0], float(ap.elev), ap.pos[1])
	var start := c - dir * (float(ap.length) * 0.5 - 30.0)
	var low := aircraft.lowest_point()
	if ap.surface == "water":
		start.y = 0.0
	start.y += -low + 0.05
	world.ensure_around(start, 700.0)
	var basis := Basis.looking_at(dir, Vector3.UP)
	aircraft.global_transform = Transform3D(basis, start)
	aircraft.linear_velocity = Vector3.ZERO
	aircraft.angular_velocity = Vector3.ZERO
	aircraft.throttle = 0.0
	GameState.current_airport = ap.id
	_landed_at = ap.id
	GameState.flags.erase("_booster_used")


func _spawn_air(ch: Dictionary) -> void:
	var p: Array = ch.spawn
	var pos := Vector3(p[0], p[1], p[2])
	world.ensure_around(pos, 400.0)
	var target := DB.airport_pos(ch.get("to", "ap_home"))
	var dir := (target - pos)
	dir.y = 0.0
	aircraft.global_transform = Transform3D(Basis.looking_at(dir.normalized(), Vector3.UP), pos)
	aircraft.linear_velocity = dir.normalized() * float(ch.get("speed", 45.0))
	aircraft.throttle = 0.8
	aircraft.gear_down = false if aircraft.design.parts.any(func(x): return DB.part(x.id).get("gear", {}).get("retract", false)) else true
	_landed_at = ""


# ============================================================ input
func _unhandled_input(event: InputEvent) -> void:
	if paused_input or aircraft == null or aircraft.is_crashed:
		return
	if event.is_action_pressed("gear"):
		aircraft.toggle_gear()
	elif event.is_action_pressed("flaps"):
		if aircraft.has_util("flaps"):
			aircraft.flaps = not aircraft.flaps
	elif event.is_action_pressed("chute"):
		if not aircraft.has_util("chute"):
			EventBus.toast.emit(tr("Kein Bremsschirm eingebaut"), "info")
		elif not aircraft.deploy_chute():
			EventBus.toast.emit(tr("Bremsschirm gerissen – zu schnell!") if aircraft.chute_used and not aircraft.chute_deployed else tr("Bremsschirm schon benutzt"), "bad")
	elif event.is_action_pressed("booster"):
		aircraft.fire_booster()
	elif event.is_action_pressed("lights"):
		if aircraft.has_util("light"):
			aircraft.lights_on = not aircraft.lights_on
		else:
			EventBus.toast.emit(tr("Kein Scheinwerfer eingebaut"), "info")
	elif event.is_action_pressed("camera"):
		cam.cycle()
	elif event.is_action_pressed("map"):
		open_map.emit()
	elif event.is_action_pressed("pause"):
		open_pause.emit()
	elif event.is_action_pressed("interact"):
		try_open_station()
	elif event.is_action_pressed("drop"):
		drop_cargo()
	elif event.is_action_pressed("respawn"):
		open_pause.emit()
	elif event is InputEventKey and event.pressed and event.physical_keycode == KEY_J:
		toggle_autopilot()


func toggle_autopilot() -> void:
	if not GameState.has_flag("autopilot"):
		EventBus.toast.emit(tr("Autopilot noch nicht erforscht"), "info")
		return
	aircraft.autopilot = not aircraft.autopilot
	if aircraft.autopilot:
		aircraft.ap_alt = maxf(aircraft.altitude, aircraft.world.height_at(aircraft.global_position.x, aircraft.global_position.z) + 80.0)
		var b := aircraft.global_transform.basis
		aircraft.ap_heading = atan2(-b.z.x, -b.z.z)
		EventBus.toast.emit(tr("Autopilot an: hält %d m") % roundi(aircraft.ap_alt), "info")


func _read_controls(delta: float) -> void:
	var a := aircraft
	var thr_axis := Input.get_action_strength("throttle_up") - Input.get_action_strength("throttle_down")
	if touch and touch.has_method("throttle_value") and touch.throttle_value() >= 0.0:
		a.throttle = touch.throttle_value()
	else:
		a.throttle = clampf(a.throttle + thr_axis * delta * 0.6, 0.0, 1.0)
	var pitch := Input.get_action_strength("pitch_up") - Input.get_action_strength("pitch_down")
	var roll := Input.get_action_strength("roll_right") - Input.get_action_strength("roll_left")
	var yaw := Input.get_action_strength("yaw_right") - Input.get_action_strength("yaw_left")
	if touch:
		var ts: Vector2 = touch.stick()
		pitch += ts.y
		roll += ts.x
		yaw += touch.yaw()
	if Settings.invert_pitch:
		pitch = -pitch
	if a.autopilot and (absf(pitch) > 0.1 or absf(roll) > 0.1):
		a.autopilot = false
		EventBus.toast.emit(tr("Autopilot aus"), "info")
	if not a.autopilot:
		a.pitch_in = clampf(pitch, -1.0, 1.0)
		a.roll_in = clampf(roll, -1.0, 1.0)
	a.yaw_in = clampf(yaw, -1.0, 1.0)
	a.brake = Input.is_action_pressed("brake") or (touch != null and touch.brake_held())
	a.reverse = Input.is_action_pressed("reverse") or (touch != null and touch.reverse_held())


# ============================================================ main loop
func _physics_process(delta: float) -> void:
	if aircraft == null or aircraft.is_crashed:
		return
	if not paused_input:
		_read_controls(delta)
	if world.tree_hit(aircraft.global_position):
		aircraft.crash(tr("In die Bäume geflogen"))


func _process(delta: float) -> void:
	if aircraft == null:
		return
	var a := aircraft
	world.stream(a.global_position, delta)
	world.focus = cam.global_position if cam else a.global_position
	if not test_flight and not challenge.has("id"):
		GameState.advance_time(delta * Settings.day_speed / 60.0)
		if GameState.day != _last_day:
			_last_day = GameState.day
			world.generate_weather()
			EventBus.toast.emit(tr("Ein neuer Tag beginnt: neue Aufträge an den Brettern."), "info")
	world.update_daylight()
	if a.is_crashed:
		hud.update_from(a, {})
		return
	# sound
	Sfx.engine(a.engine_kind if a.throttle > 0.0 or a.airspeed > 5.0 else "", a.throttle, a.airspeed)
	Sfx.wind(a.airspeed)
	Sfx.creak(a.stress)
	_stats_timer -= delta
	if _stats_timer <= 0.0:
		_stats_timer = 0.5
		a.update_mass()
		_stats_cache = AircraftStats.compute(a.design, {"fuel_frac": GameState.fuel / maxf(GameState.fuel_capacity(), 0.01), "cargo": a.cargo_points()})
	if not test_flight:
		_cargo_logic(delta)
		_air_missions(delta)
		_discoveries()
	_challenge_logic(delta)
	_ground_logic(delta)
	_check_waypoint()
	_tips(delta)
	hud.update_from(a, _hud_info())
	_prev_ground = a.on_ground


func _hud_info() -> Dictionary:
	var a := aircraft
	var b := a.global_transform.basis
	var info := {
		"fuel_cap": GameState.fuel_capacity(), "battery_cap": GameState.battery_capacity(),
		"range_km": _stats_cache.get("range_km", 0.0), "heading": atan2(-b.z.x, b.z.z),
	}
	var target := _target()
	if not target.is_empty():
		var tp: Vector3 = target.pos
		var d := Vector2(tp.x - a.global_position.x, tp.z - a.global_position.z)
		info.bearing = atan2(d.x, -d.y)
		info.target_text = "%s · %.1f km" % [target.name, d.length() / 1000.0]
		if target.has("extra"):
			info.target_text += " · " + str(target.extra)
	var mt: Array = []
	var fragile := 0.0
	var comfort := -1.0
	for m in GameState.missions_active:
		var line := "%s" % tr(m.name)
		var t_left := INF
		for it in GameState.cargo_hold:
			if int(it.mission) == int(m.uid):
				if float(m.time_limit) > 0.0:
					t_left = minf(t_left, float(it.time_left))
				var c: Dictionary = DB.cargo[it.cargo]
				if c.has("max_g"):
					fragile = maxf(fragile, float(c.max_g) * (1.3 if GameState.has_flag("cushion") else 1.0))
				if c.cat == "passenger":
					comfort = float(it.comfort)
		if t_left != INF:
			line += "  " + tr("Zeit") + " " + UI.time_text(t_left)
		mt.append(line)
	if not test_flight and not challenge.is_empty():
		mt.append(tr("Herausforderung: %s") % UI.time_text(_challenge_time))
	if test_flight:
		mt.append(tr("Testflug – Esc für Menü / zurück zum Hangar"))
	info.mission_text = "\n".join(mt)
	info.fragile_limit = fragile
	info.comfort = comfort
	var storm := world.storm_at(a.global_position)
	if not storm.is_empty():
		var rid := MapUI.island_research(storm.id)
		info.storm = tr("Sturmfront vor %s! Gebiet noch gesperrt – kehr um.") % tr(storm.name)
		if rid != "":
			info.storm += " " + tr("(Forschung: %s)") % tr(DB.research[rid].name)
	elif world.edge_factor(a.global_position) > 0.0:
		info.storm = tr("Rand des Archipels – hier geht es nicht weiter. Kehr um.")
	info.terrain_warn = a.agl < 40.0 and a.vertical_speed < -9.0 and not a.on_ground
	var ap := world.airport_at(a.global_position)
	if a.on_ground and a.ground_speed < 2.5 and not ap.is_empty() and not test_flight:
		info.prompt = tr("%s: Enter / Tippen = Station öffnen") % tr(ap.name)
	elif a.on_ground and a.ground_speed < 2.0 and test_flight:
		info.prompt = tr("Esc: zurück zum Hangar")
	if a.on_ground and a.throttle == 0.0 and a.ground_speed < 1.0 and ap.is_empty() and not test_flight:
		info.prompt = tr("Gas geben (W / Shift), um zu rollen")
	return info


## Airborne event for the tutorial and one-time context tips.
func _tips(delta: float) -> void:
	var a := aircraft
	if not a.on_ground and a.agl > 15.0 and not _was_airborne:
		_was_airborne = true
		EventBus.tutorial_event.emit("airborne")
		if GameState.stats.flights >= 2:
			Tutorial.tip("map")
	if test_flight:
		return
	if a.stalled and not a.on_ground and a.agl > 10.0:
		Tutorial.tip("stall")
	if a.stress > 0.85:
		Tutorial.tip("stress")
	var cap := GameState.fuel_capacity()
	if cap > 0.0 and GameState.fuel < cap * 0.15 and not a.on_ground:
		Tutorial.tip("fuel_low")
	if not world.storm_at(a.global_position).is_empty():
		Tutorial.tip("storm")
	var t := GameState.time_of_day
	if (t > 19.5 or t < 5.0) and GameState.creative_time < 0.0:
		Tutorial.tip("night")
	if a.on_ground and a.throttle > 0.9 and a.ground_speed > 8.0:
		_full_throttle_ground += delta
		if _full_throttle_ground > 22.0:
			Tutorial.tip("no_takeoff")
	else:
		_full_throttle_ground = 0.0


## Data the map needs about the aircraft.
func map_info() -> Dictionary:
	var b := aircraft.global_transform.basis
	return {"pos": aircraft.global_position, "heading": atan2(-b.z.x, b.z.z), "range_km": float(_stats_cache.get("range_km", 0.0))}


func _check_waypoint() -> void:
	if waypoint == Vector3.INF:
		return
	var p := aircraft.global_position
	if Vector2(p.x - waypoint.x, p.z - waypoint.z).length() < 150.0:
		waypoint = Vector3.INF
		_refresh_markers()
		waypoint_reached.emit()
		Sfx.play("coin")
		EventBus.toast.emit(tr("Wegpunkt erreicht."), "good")


func _target() -> Dictionary:
	if waypoint != Vector3.INF:
		return {"pos": waypoint, "name": tr("Wegpunkt")}
	if challenge.has("to"):
		var ap := DB.airport(challenge.to)
		return {"pos": DB.airport_pos(challenge.to), "name": tr(ap.name)}
	for m in GameState.missions_active:
		if not m.target.is_empty():
			var p: Array = m.target.pos
			var extra := ""
			if m.type == "weather":
				extra = tr("Höhe %d m") % int(p[1])
				if _weather_hold.has(int(m.uid)):
					extra += " · %d%%" % roundi(_weather_hold[int(m.uid)] / float(m.target.hold) * 100.0)
			var res := {"pos": Vector3(p[0], p[1], p[2]), "name": tr(m.name)}
			if extra != "":
				res.extra = extra
			return res
		var has_cargo := GameState.cargo_hold.any(func(it): return int(it.mission) == int(m.uid))
		if has_cargo:
			var dest := MissionManager.current_destination(m)
			return {"pos": DB.airport_pos(dest), "name": tr(DB.airport(dest).name)}
	for m in GameState.missions_active:
		if MissionManager.pending_units(m, GameState.current_airport) == 0 and m.cargo != "" and m.from != GameState.current_airport:
			return {"pos": DB.airport_pos(m.from), "name": tr("Abholen: %s") % tr(DB.airport(m.from).name)}
	return {}


# ============================================================ gameplay
func _cargo_logic(delta: float) -> void:
	var a := aircraft
	var lim_g_mul := 1.3 if GameState.has_flag("cushion") else 1.0
	for it in GameState.cargo_hold:
		var c: Dictionary = DB.cargo[it.cargo]
		it.age = float(it.age) + delta
		var m := MissionManager.find_active(int(it.mission))
		if not m.is_empty() and float(m.time_limit) > 0.0:
			var before := float(it.time_left)
			it.time_left = before - delta
			if before >= 0.0 and float(it.time_left) < 0.0:
				EventBus.toast.emit(tr("%s ist verdorben!") % tr(c.name), "bad")
		if c.has("max_g") and not it.damaged and not a.on_ground:
			if absf(a.g_load) > float(c.max_g) * lim_g_mul:
				it.damaged = true
				EventBus.toast.emit(tr("%s beschädigt: zu hohe G-Last!") % tr(c.name), "bad")
		if c.cat == "passenger" and not a.on_ground:
			var disc := maxf(absf(a.g_load - 1.0) - 0.4, 0.0) * 12.0 + a.turbulence_level * 40.0
			var bank := absf(asin(clampf(a.global_transform.basis.x.y, -1.0, 1.0)))
			if bank > deg_to_rad(50.0):
				disc += 6.0
			it.comfort = clampf(float(it.comfort) - disc * delta, 0.0, 100.0)


func _on_touchdown(sink: float, surface: String) -> void:
	var lim_mul := 1.3 if GameState.has_flag("cushion") else 1.0
	for it in GameState.cargo_hold:
		var c: Dictionary = DB.cargo[it.cargo]
		if c.has("max_sink") and sink > float(c.max_sink) * lim_mul and not it.damaged:
			it.damaged = true
			EventBus.toast.emit(tr("%s beschädigt: Landung zu hart!") % tr(c.name), "bad")
		if c.cat == "passenger" and sink > 2.5:
			it.comfort = maxf(0.0, float(it.comfort) - 25.0)
	var txt := tr("Aufsetzen: %.1f m/s") % sink
	txt += " – " + (tr("butterweich!") if sink < 1.2 else (tr("gut") if sink < 2.2 else tr("hart")))
	EventBus.toast.emit(txt, "info")
	EventBus.tutorial_event.emit("touchdown_" + surface)


func _air_missions(delta: float) -> void:
	var a := aircraft
	for m in GameState.missions_active.duplicate():
		if m.type != "weather":
			continue
		var p: Array = m.target.pos
		var tp := Vector3(p[0], p[1], p[2])
		var d := Vector2(tp.x - a.global_position.x, tp.z - a.global_position.z).length()
		var inside: bool = d < float(m.target.radius) and absf(a.altitude - tp.y) < float(m.target.alt_tol)
		var uid := int(m.uid)
		if inside and not a.has_util("weather"):
			if not _weather_hold.has(-uid):
				_weather_hold[-uid] = true
				EventBus.toast.emit(tr("Ohne Wetterinstrument kann hier nichts gemessen werden."), "bad")
			continue
		if inside:
			_weather_hold[uid] = _weather_hold.get(uid, 0.0) + delta
			if _weather_hold[uid] >= float(m.target.hold):
				var steadiness := clampf(1.0 - absf(a.vertical_speed) / 6.0, 0.0, 1.0)
				var res := MissionManager.complete_air_mission(m, 0.5 + steadiness * 0.5)
				_weather_hold.erase(uid)
				Sfx.play("jingle")
				EventBus.toast.emit(tr("Messung abgeschlossen! %s  +%s  +%d FP") % [UI.stars(res.stars), Economy.format_money(res.money), res.fp], "info")
				_refresh_markers()
		elif _weather_hold.has(uid):
			_weather_hold[uid] = maxf(0.0, float(_weather_hold[uid]) - delta * 2.0)
	# falling drop crates
	for dr in _drops.duplicate():
		var body: RigidBody3D = dr.body
		if not is_instance_valid(body):
			_drops.erase(dr)
			continue
		var v := body.linear_velocity
		body.apply_central_force(-v * v.length() * 2.2)    # parachute drag
		var ground := maxf(world.height_at(body.global_position.x, body.global_position.z), 0.0)
		if body.global_position.y < ground + 1.2 or dr.t > 60.0:
			_drops.erase(dr)
			_resolve_drop(dr, body.global_position)
			body.queue_free()
		dr.t += delta


func drop_cargo() -> void:
	if test_flight:
		return
	if not aircraft.has_util("drop"):
		EventBus.toast.emit(tr("Keine Abwurfluke eingebaut"), "info")
		return
	for it in GameState.cargo_hold:
		var m := MissionManager.find_active(int(it.mission))
		if m.is_empty() or m.type != "drop":
			continue
		it.units = int(it.units) - 1
		if int(it.units) <= 0:
			GameState.cargo_hold.erase(it)
		var body := RigidBody3D.new()
		var mi := MeshInstance3D.new()
		var g := MeshGen.new()
		g.box(Vector3.ZERO, Vector3(1, 1, 1), Pal.WOOD)
		g.blob(Vector3(0, 3.5, 0), Vector3(2.2, 1.0, 2.2), Pal.CORAL, 6, 3)
		mi.mesh = g.commit()
		body.add_child(mi)
		var cs := CollisionShape3D.new()
		var bs := BoxShape3D.new()
		cs.shape = bs
		body.add_child(cs)
		body.mass = 40.0
		body.collision_layer = 4
		body.collision_mask = 1
		add_child(body)
		body.global_position = aircraft.global_position + Vector3(0, -2.5, 0)
		body.linear_velocity = aircraft.linear_velocity
		_drops.append({"body": body, "mission": int(m.uid), "t": 0.0})
		_drop_results[int(m.uid)] = _drop_results.get(int(m.uid), {"dropped": 0, "hits": 0, "best": INF})
		_drop_results[int(m.uid)].dropped += 1
		aircraft.update_mass()
		EventBus.toast.emit(tr("Abwurf!"), "info")
		return
	EventBus.toast.emit(tr("Keine Abwurffracht an Bord"), "info")


func _resolve_drop(dr: Dictionary, pos: Vector3) -> void:
	var m := MissionManager.find_active(int(dr.mission))
	if m.is_empty():
		return
	var p: Array = m.target.pos
	var d := Vector2(pos.x - p[0], pos.z - p[2]).length()
	var r: Dictionary = _drop_results[int(dr.mission)]
	r.best = minf(r.best, d)
	if d <= float(m.target.radius):
		r.hits += 1
		EventBus.toast.emit(tr("Treffer! %d m vom Ziel") % roundi(d), "info")
	else:
		EventBus.toast.emit(tr("Daneben: %d m vom Ziel") % roundi(d), "bad")
	var left := 0
	for it in GameState.cargo_hold:
		if int(it.mission) == int(dr.mission):
			left += int(it.units)
	var falling := _drops.any(func(x): return x.mission == dr.mission)
	if left == 0 and not falling:
		if r.hits > 0:
			var res := MissionManager.complete_air_mission(m, float(r.hits) / float(r.dropped))
			Sfx.play("jingle")
			EventBus.toast.emit(tr("Abwurf erfolgreich! %s  +%s  +%d FP") % [UI.stars(res.stars), Economy.format_money(res.money), res.fp], "info")
		else:
			MissionManager.fail(m, tr("Ziel verfehlt"))
			EventBus.toast.emit(tr("Abwurf-Auftrag gescheitert: Ziel verfehlt"), "bad")
		_refresh_markers()


func _discoveries() -> void:
	var pos := aircraft.global_position
	for d in DB.discoveries:
		if GameState.discovered.has(d.id):
			continue
		var p: Array = d.pos
		if pos.distance_to(Vector3(p[0], p[1], p[2])) < float(d.radius):
			GameState.discovered[d.id] = true
			GameState.add_fp(int(d.fp))
			world.hide_balloon(d.id)
			Sfx.play("pop")
			EventBus.toast.emit(tr("Entdeckt: %s  +%d FP") % [tr(d.name), int(d.fp)], "info")
			EventBus.discovery_found.emit(d)


func _ground_logic(delta: float) -> void:
	var a := aircraft
	if a.on_ground and a.ground_speed < 1.5:
		_stopped_timer += delta
	else:
		_stopped_timer = 0.0
	if a.chute_deployed and a.ground_speed < 1.0:
		a.chute_deployed = false
	var ap := world.airport_at(a.global_position)
	if a.on_ground and not ap.is_empty() and _stopped_timer > 0.5 and _landed_at != ap.id:
		_landed_at = ap.id
		GameState.current_airport = ap.id
		EventBus.landed.emit(ap.id, a.last_sink)
		if ap.get("hidden", false) and not GameState.discovered.has(ap.id):
			GameState.discovered[ap.id] = true
			GameState.add_fp(5)
			EventBus.toast.emit(tr("Versteckten Landeplatz entdeckt: %s  +5 FP") % tr(ap.name), "info")
		if not test_flight:
			SaveSystem.save_game()
	if not a.on_ground and a.agl > 30.0:
		_landed_at = ""


func _challenge_logic(delta: float) -> void:
	if challenge.is_empty() or _challenge_done:
		return
	_challenge_time += delta
	var a := aircraft
	if a.on_ground and a.ground_speed < 1.5:
		var ap := world.airport_at(a.global_position)
		if not ap.is_empty() and ap.id == challenge.to and _challenge_time > 3.0:
			_challenge_done = true
			EventBus.story_event.emit("challenge_done:" + str(_challenge_time))


func try_open_station() -> void:
	var a := aircraft
	if test_flight or not a.on_ground or a.ground_speed > 2.5:
		return
	var ap := world.airport_at(a.global_position)
	if ap.is_empty():
		EventBus.toast.emit(tr("Hier ist kein Flugplatz."), "info")
		return
	GameState.current_airport = ap.id
	open_station.emit(ap.id)


func _on_crash(reason: String) -> void:
	GameState.stats.crashes = int(GameState.stats.crashes) + 1
	if reason == tr("Ins Wasser gestürzt"):
		Tutorial.tip("water")
	var boom := CPUParticles3D.new()
	boom.amount = 60
	boom.one_shot = true
	boom.explosiveness = 0.9
	boom.lifetime = 2.0
	boom.direction = Vector3.UP
	boom.spread = 70.0
	boom.initial_velocity_min = 6.0
	boom.initial_velocity_max = 16.0
	var sm := SphereMesh.new()
	sm.radius = 0.6
	sm.height = 1.2
	sm.radial_segments = 6
	sm.rings = 3
	var mat := StandardMaterial3D.new()
	mat.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	mat.albedo_color = Pal.STONE
	sm.material = mat
	boom.mesh = sm
	add_child(boom)
	boom.global_position = aircraft.global_position
	boom.emitting = true
	crashed.emit(reason)


func _refresh_markers() -> void:
	world.clear_markers()
	if waypoint != Vector3.INF:
		world.add_marker(waypoint, 0.0, "waypoint")
	for m in GameState.missions_active:
		if m.target.is_empty():
			continue
		var p: Array = m.target.pos
		if m.type == "weather":
			world.add_marker(Vector3(p[0], p[1], p[2]), float(m.target.radius), "weather")
		elif m.type == "drop":
			world.add_marker(Vector3(p[0], p[1], p[2]), float(m.target.radius), "fire")


func refresh() -> void:
	_refresh_markers()
	aircraft.update_mass()


func cleanup() -> void:
	Sfx.stop_loops()
	if world:
		world.clear_markers()
