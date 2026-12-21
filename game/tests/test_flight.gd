extends "res://tests/test_case.gd"
## Live flight model on a flat test strip (physics runs headless with --fixed-fps).
## The strip sits well above sea level (y = 0 is water for the wheels).

const GROUND := 20.0


func _strip() -> StaticBody3D:
	var b := StaticBody3D.new()
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	bs.size = Vector3(400, 2, 4000)
	cs.shape = bs
	cs.position = Vector3(0, GROUND - 1.0, 0)
	b.add_child(cs)
	b.collision_layer = 1
	return b


func _plane(parent: Node) -> Aircraft:
	var a := Aircraft.new()
	parent.add_child(a)
	a.test_flight = true
	a.setup(AircraftDesign.from_dict(DB.presets.starter.design), [])
	var low := a.lowest_point()
	a.global_position = Vector3(0, GROUND - low + 0.05, 1500)
	return a


func test_starter_takes_off_and_climbs() -> void:
	fresh_game()
	GameState.flags["brakes"] = true
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_strip())
	var a := _plane(holder)
	# settle on the gear
	for i in 60:
		await tree.physics_frame
	check(a.on_ground, "steht auf dem Fahrwerk")
	check(not a.is_crashed, "nicht kaputt beim Abstellen")
	a.throttle = 1.0
	var lift_off_dist := -1.0
	var start_z := a.global_position.z
	for i in 60 * 40:
		if a.airspeed > 30.0:
			a.pitch_in = 0.35
		await tree.physics_frame
		if not a.on_ground and lift_off_dist < 0.0 and a.global_position.y > GROUND + 3.0:
			lift_off_dist = absf(a.global_position.z - start_z)
		if a.is_crashed or a.global_position.y > GROUND + 60.0:
			break
	check(not a.is_crashed, "kein Absturz beim Start")
	check(lift_off_dist > 0.0, "hebt ab")
	check(lift_off_dist < 600.0, "Startstrecke %.0f m" % lift_off_dist)
	check(a.global_position.y > GROUND + 40.0, "steigt (Höhe %.1f)" % (a.global_position.y - GROUND))
	holder.queue_free()
	await tree.physics_frame


func test_brakes_stop_the_plane() -> void:
	fresh_game()
	GameState.flags["brakes"] = true
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_strip())
	var a := _plane(holder)
	for i in 30:
		await tree.physics_frame
	a.linear_velocity = Vector3(0, 0, -20)
	a.has_brakes = true
	a.brake = true
	for i in 60 * 8:
		await tree.physics_frame
	check(a.ground_speed < 1.0, "bremst ab (%.1f m/s)" % a.ground_speed)
	check(not a.is_crashed, "nicht kaputt")
	holder.queue_free()
	await tree.physics_frame


func test_overspeed_breaks_wooden_wing() -> void:
	fresh_game()
	var holder := Node3D.new()
	root.add_child(holder)
	var a := Aircraft.new()
	holder.add_child(a)
	a.test_flight = true
	a.setup(AircraftDesign.from_dict(DB.presets.starter.design), [])
	a.global_position = Vector3(0, 800, 0)
	a.gravity_scale = 0.0
	var parts_before := a.design.count()
	for i in 60:
		a.linear_velocity = Vector3(0, 0, -75)
		await tree.physics_frame
	check(a.design.count() < parts_before, "Teil bricht bei 270 km/h ab (%d -> %d)" % [parts_before, a.design.count()])
	check(not a.is_crashed, "Cockpit hält länger als die Holzflügel")
	holder.queue_free()
	await tree.physics_frame


func _sea_plane(parent: Node, floats: bool) -> Aircraft:
	var dd: Dictionary = DB.presets.starter.design.duplicate(true)
	if floats:
		dd.parts = dd.parts.filter(func(p): return p.id != "gear_nose")
		for p in dd.parts:
			if p.id == "gear_fixed":
				p.id = "gear_float"
	var a := Aircraft.new()
	parent.add_child(a)
	a.test_flight = true
	a.setup(AircraftDesign.from_dict(dd), [])
	a.global_position = Vector3(0, -a.lowest_point() + 0.6, 0)
	return a


func test_floats_keep_the_plane_on_water() -> void:
	fresh_game()
	var holder := Node3D.new()
	root.add_child(holder)
	var a := _sea_plane(holder, true)
	var why := [""]
	a.crashed.connect(func(r): why[0] = r)
	for i in 60 * 4:
		await tree.physics_frame
	check(not a.is_crashed, "schwimmt (%s)" % why[0])
	check(a.on_water, "liegt auf dem Wasser")
	check(absf(a.global_position.y) < 3.0, "sinkt nicht (y %.2f)" % a.global_position.y)
	# taxi on the water
	a.throttle = 0.6
	for i in 60 * 4:
		await tree.physics_frame
	check(a.ground_speed > 3.0, "fährt auf dem Wasser (%.1f m/s)" % a.ground_speed)
	check(not a.is_crashed, "bleibt heil beim Wassertaxi")
	holder.queue_free()
	await tree.physics_frame


func test_wheels_on_water_crash() -> void:
	fresh_game()
	var holder := Node3D.new()
	root.add_child(holder)
	var a := _sea_plane(holder, false)
	a.linear_velocity = Vector3(0, -2, -25)
	for i in 60 * 5:
		await tree.physics_frame
		if a.is_crashed:
			break
	check(a.is_crashed, "ohne Schwimmer: Bruchlandung im Wasser")
	holder.queue_free()
	await tree.physics_frame


## Wings far forward, main gear behind the centre of mass: the elevator rotates the plane
## onto its tail where the wing stalls. The runway limiter must keep it flyable.
func test_forward_wing_still_lifts_off() -> void:
	fresh_game()
	var dd: Dictionary = DB.presets.starter.design.duplicate(true)
	for p in dd.parts:
		if p.id == "w_hl_m":
			p.id = "w_hl_s"
			p.pos[2] = 0.6
		if p.id == "gear_fixed":
			p.pos = [signf(p.pos[0]) * 1.2, -0.4, 1.6]
	var des := AircraftDesign.from_dict(dd)
	var s := AircraftStats.compute(des)
	check(s.warnings.size() == 1 and s.warnings[0].begins_with("Nase zeigt nach unten"), "nur die Bugrad-Warnung: %s" % [s.warnings])
	var holder := Node3D.new()
	root.add_child(holder)
	holder.add_child(_strip())
	var a := Aircraft.new()
	holder.add_child(a)
	a.test_flight = true
	a.setup(des, [])
	a.global_position = Vector3(0, GROUND - a.lowest_point() + 0.05, 1500)
	var broken := []
	a.part_broken.connect(func(_u, n): broken.append(n))
	for i in 60:
		await tree.physics_frame
	a.throttle = 1.0
	var lift_speed := -1.0
	for i in 60 * 40:
		if a.airspeed > s.v_takeoff * 0.9:
			a.pitch_in = 1.0     # full back stick, like a finger on the iPad
		await tree.physics_frame
		if lift_speed < 0.0 and a.global_position.y > GROUND + 3.0:
			lift_speed = a.airspeed
		if a.is_crashed or a.global_position.y > GROUND + 40.0:
			break
	check(not a.is_crashed, "kein Absturz")
	check(broken.is_empty(), "nichts bricht: %s" % [broken])
	check(lift_speed > 0.0 and lift_speed < s.v_takeoff * 1.3, "hebt nahe der angezeigten Geschwindigkeit ab (%.0f / %.0f km/h)" % [lift_speed * 3.6, s.v_takeoff * 3.6])
	check(a.global_position.y > GROUND + 30.0, "steigt")
	holder.queue_free()
	await tree.physics_frame
