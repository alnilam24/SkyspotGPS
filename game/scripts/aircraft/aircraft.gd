class_name Aircraft
extends RigidBody3D
## One aircraft in flight: a single RigidBody3D with compound collision and the simplified
## flight model (per-surface lift with stall, parasitic + induced drag, thrust, ray suspension,
## floats, structural limits).

signal crashed(reason: String)
signal part_broken(uid: int, name: String)
signal touched_down(sink_rate: float, surface: String)
signal gear_damaged(name: String)

const MAX_DEFLECTION := 0.32      # rad (~18°)
const STRESS_WARN := 0.9
const BREAK_TIME := 0.25

var world: Node = null            # provides wind_at, density_at, surface_at, height_at, tree_hit
var design: AircraftDesign
var hold: Array = []              # cargo items (shared with GameState.cargo_hold)
var test_flight := false

# controls
var throttle := 0.0
var pitch_in := 0.0
## Elevator trim in pitch-input units: set from the geometry, then refined in level flight.
var trim := 0.0
var roll_in := 0.0
var yaw_in := 0.0
var brake := false
var reverse := false
var flaps := false
var chute_deployed := false
var chute_used := false
var gear_down := true
var lights_on := false
var booster_left := 0.0
var autopilot := false
var ap_alt := 0.0
var ap_heading := 0.0

# state (read by HUD and mission logic)
var airspeed := 0.0
var ground_speed := 0.0
var vertical_speed := 0.0
var altitude := 0.0
var agl := 0.0
var g_load := 1.0
var max_g_flight := 1.0
var stalled := false
var stress := 0.0
var stress_part := ""
var on_ground := false
var on_water := false
var wheels_touching := 0
var last_sink := 0.0
var ground_surface := ""
var is_crashed := false
var fuel_empty := false
var flight_time := 0.0
var distance_flown := 0.0
var air_time := 0.0
var turbulence_level := 0.0
var engine_kind := ""
var has_brakes := false

var _surfaces: Array = []
var _wheels: Array = []
var _engines: Array = []
var _cda := 0.0
var _drag_center := Vector3.ZERO
var _retract_cda := 0.0
var _flags := {}
var _part_limits: Array = []      # {uid, name, max_speed, max_g, timer}
var _adj := {}
var _mesh_inst: MeshInstance3D
var _outline_inst: MeshInstance3D
var _props: Array = []
var _retract_nodes: Array = []
var _light_nodes: Array = []
var _chute_node: MeshInstance3D
var _booster_nodes: Array = []
var _shape_owners: Array = []
var _was_airborne := false
var _v_rotate := 0.0               # stats take-off speed: from here on the stick lifts the nose
var _rot_limit := 0.17             # highest nose-up attitude on the runway (wing stays below stall)
var _alpha_ratio := 0.0            # wing angle of attack / stall angle, last physics step
var _air_peak := 0.0               # highest point above the runway during the current hop
var _agl_ground := 0.0
var _airborne_timer := 0.0
var _gear_anim := 1.0
var _mass_timer := 0.0
var _crash_timer := 0.0
var _rng := RandomNumberGenerator.new()
var _wheel_overload := {}


func _ready() -> void:
	contact_monitor = true
	max_contacts_reported = 6
	continuous_cd = true
	can_sleep = false
	# All air drag comes from the flight model; the engine's default damping must not add any.
	angular_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	angular_damp = 0.6
	linear_damp_mode = RigidBody3D.DAMP_MODE_REPLACE
	linear_damp = 0.0
	center_of_mass_mode = RigidBody3D.CENTER_OF_MASS_MODE_CUSTOM
	var pm := PhysicsMaterial.new()
	pm.friction = 0.35
	pm.bounce = 0.0
	physics_material_override = pm
	collision_layer = 2
	collision_mask = 1
	_rng.randomize()


## Build everything from a design. Call before adding forces.
func setup(d: AircraftDesign, cargo_hold: Array) -> void:
	design = AircraftBuilder.normalized(d)
	if not test_flight:
		# parts broken off earlier stay missing until repaired at a station
		for q in GameState.lost_parts:
			design.remove(int(q.uid))
	hold = cargo_hold
	_adj = AircraftBuilder.adjacency(design)
	_rebuild()
	has_brakes = GameState.has_flag("brakes")


func _rebuild() -> void:
	for c in get_children():
		if c is CollisionShape3D or c is MeshInstance3D or c is SpotLight3D or c is GPUParticles3D or c is CPUParticles3D:
			remove_child(c)
			c.queue_free()
	var b := AircraftBuilder.build(design)
	_mesh_inst = MeshInstance3D.new()
	_mesh_inst.mesh = b.mesh
	add_child(_mesh_inst)
	if b.outline != null and Settings.quality != "low":
		_outline_inst = MeshInstance3D.new()
		_outline_inst.mesh = b.outline
		_outline_inst.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		add_child(_outline_inst)
	for s in b.shapes:
		var cs := CollisionShape3D.new()
		cs.shape = s.shape
		cs.transform = s.xform
		add_child(cs)
	_props.clear()
	for p in b.props:
		var mi := MeshInstance3D.new()
		mi.mesh = p.mesh
		mi.transform = Transform3D(p.basis, p.pos)
		add_child(mi)
		_props.append(mi)
	_retract_nodes.clear()
	for r in b.retract:
		var mi2 := MeshInstance3D.new()
		mi2.mesh = r.mesh
		mi2.position = r.top
		add_child(mi2)
		_retract_nodes.append({"node": mi2, "top": r.top})
	_light_nodes.clear()
	for l in b.lights:
		var sl := SpotLight3D.new()
		sl.position = l.pos
		sl.look_at_from_position(l.pos, l.pos + l.dir, Vector3.UP if absf((l.dir as Vector3).y) < 0.9 else Vector3.FORWARD)
		sl.spot_range = 160.0
		sl.spot_angle = 28.0
		sl.light_energy = 3.0
		sl.light_color = Color("fff3c4")
		sl.visible = lights_on
		add_child(sl)
		_light_nodes.append(sl)
	_chute_node = null
	if b.chute_pos != Vector3.INF:
		var g := MeshGen.new()
		g.blob(Vector3(0, 0, 0), Vector3(2.4, 1.2, 2.4), Pal.CORAL, 8, 4)
		_chute_node = MeshInstance3D.new()
		_chute_node.mesh = g.commit()
		_chute_node.position = (b.chute_pos as Vector3) + Vector3(0, 0.6, 7.0)
		_chute_node.rotation = Vector3(PI * 0.5, 0, 0)
		_chute_node.visible = false
		add_child(_chute_node)
	_booster_nodes.clear()
	for bo in b.booster:
		var gm := MeshGen.new()
		gm.cylinder(0.0, 1.6, 0.18, 0.02, 6, Pal.EMBER)
		var fl := MeshInstance3D.new()
		fl.mesh = gm.commit()
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.albedo_color = Pal.EMBER
		fl.material_override = m
		fl.position = bo.pos
		fl.visible = false
		add_child(fl)
		_booster_nodes.append(fl)
	_collect_physics()
	update_mass()


func _collect_physics() -> void:
	_surfaces.clear()
	_wheels.clear()
	_engines.clear()
	_part_limits.clear()
	_cda = 0.0
	_retract_cda = 0.0
	_flags.clear()
	var dpos := Vector3.ZERO
	var dsum := 0.0
	engine_kind = ""
	for p in design.parts:
		var d := DB.part(p.id)
		var dr := PartGeo.drag(p) - float(d.get("drag_reduce", 0.0))
		_cda += dr
		var bx: Array = PartGeo.box(p)
		dpos += (bx[0] as Transform3D).origin * maxf(dr, 0.0)
		dsum += maxf(dr, 0.0)
		for s in PartGeo.surfaces(p):
			_surfaces.append(s)
		if d.has("gear"):
			var w := PartGeo.wheel(p)
			w["compress"] = 0.0
			w["contact"] = false
			w["broken"] = false
			if w.float:
				# a float is long: it carries at its bow and stern, which keeps the nose out of the water
				var along := (PartGeo.xform(p).basis * Vector3(0, 0, 1)).normalized() * float(d.size[2]) * 0.4
				for sgn in [-1.0, 1.0]:
					var wf := w.duplicate()
					wf["top"] = (w.top as Vector3) + along * sgn
					wf["buoy"] = float(w.buoy) * 0.5
					_wheels.append(wf)
			else:
				_wheels.append(w)
			if d.gear.retract:
				_retract_cda += PartGeo.drag(p)
		if d.has("engine"):
			var e := PartGeo.engine(p)
			_engines.append(e)
			if int(e.get("booster", 0)) == 0:
				if e.get("jet", false):
					engine_kind = "jet"
				elif e.get("electric", false) and engine_kind == "":
					engine_kind = "electric"
				elif engine_kind != "jet":
					engine_kind = "prop"
		var u: String = d.get("util", "")
		if u != "":
			_flags[u] = true
		_part_limits.append({"uid": p.uid, "name": d.name, "max_speed": float(d.get("max_speed", 999.0)), "max_g": float(d.get("max_g", 99.0)), "timer": 0.0, "wing": d.has("wing")})
	_cda = maxf(_cda, 0.02)
	_drag_center = dpos / maxf(dsum, 0.001)
	_compute_control_sensitivity()


func _compute_control_sensitivity() -> void:
	var mp := AircraftBuilder.mass_properties(design, GameState.fuel, CargoLogic.mass_points(design, hold))
	var com: Vector3 = mp.com
	for s in _surfaces:
		var r: Vector3 = (s.pos as Vector3) - com
		var n: Vector3 = s.normal
		var t := r.cross(n)
		var lever := maxf(r.length(), 0.01)
		var sp := clampf(t.dot(Vector3(1, 0, 0)) / lever, -1.0, 1.0)     # pitch up = +X torque
		var sr := clampf(t.dot(Vector3(0, 0, -1)) / lever, -1.0, 1.0)    # roll right = -Z torque
		var sy := clampf(t.dot(Vector3(0, -1, 0)) / lever, -1.0, 1.0)    # yaw right = -Y torque
		match s.role:
			"wing":
				sp = 0.0
				sy = 0.0
			"canard", "htail":
				sr = 0.0
				sy = 0.0 if absf(n.y) > 0.7 else sy
			"vtail":
				sp = 0.0
				sr = 0.0
			"vee":
				sr = 0.0
		s["sp"] = sp if absf(sp) > 0.15 else 0.0
		s["sr"] = sr if absf(sr) > 0.15 else 0.0
		s["sy"] = sy if absf(sy) > 0.15 else 0.0
		if s.role in ["htail", "canard", "vee"] and s.sp != 0.0:
			s.sp = signf(s.sp)
		if s.role in ["vtail", "vee"] and s.sy != 0.0:
			s.sy = signf(s.sy)
		if s.role == "wing" and s.sr != 0.0:
			s.sr = signf(s.sr)
	trim = _static_trim(com, float(mp.mass))
	var stall := INF
	for s in _surfaces:
		if s.role == "wing":
			stall = minf(stall, float(s.stall))
	_rot_limit = clampf(stall - Aero.WING_INCIDENCE - deg_to_rad(3.0), deg_to_rad(5.0), deg_to_rad(11.0)) if stall != INF else deg_to_rad(10.0)
	_v_rotate = float(AircraftStats.compute(design, {"cargo": CargoLogic.mass_points(design, hold)}).v_takeoff)


## Elevator setting that balances the wing's pitching moment in cruise, so a plane whose
## lift sits behind its centre of mass (stable, nose-heavy) does not dive by itself.
func _static_trim(com: Vector3, m: float) -> float:
	var w_lift := 0.0
	var w_z := 0.0
	var tail_area := 0.0
	var tail_z := 0.0
	var tail_cla := 0.0
	var tail_sp := 0.0
	for s in _surfaces:
		var horiz := absf((s.normal as Vector3).y)
		if s.role == "wing":
			var wgt: float = float(s.area) * float(s.cla) * horiz
			w_lift += wgt
			w_z += (s.pos as Vector3).z * wgt
		elif float(s.sp) != 0.0:
			var a: float = float(s.area) * horiz
			tail_area += a
			tail_z += (s.pos as Vector3).z * a
			tail_cla += float(s.cla) * a
			tail_sp = float(s.sp)
	if w_lift <= 0.0 or tail_area <= 0.0:
		return 0.0
	w_z /= w_lift
	tail_z /= tail_area
	tail_cla /= tail_area
	if absf(tail_z - w_z) < 0.5:
		return 0.0
	var st := AircraftStats.compute(design, {"cargo": CargoLogic.mass_points(design, hold)})
	var v := maxf(float(st.v_cruise), maxf(float(st.v_takeoff) * 1.3, 20.0))
	var q := 0.5 * Aero.RHO0 * v * v
	var weight := m * Aero.G
	# moment balance about the CoM: L_w (z_w - z_c) + L_t (z_t - z_c) = 0, L_w + L_t = W
	var l_tail := -weight * (w_z - com.z) / (tail_z - w_z)
	var cl_tail := l_tail / (q * tail_area)
	var defl := cl_tail / maxf(tail_cla, 0.1)
	return clampf(defl / (MAX_DEFLECTION * tail_sp), -0.8, 0.8)


func update_mass() -> void:
	var mp := AircraftBuilder.mass_properties(design, GameState.fuel, CargoLogic.mass_points(design, hold))
	mass = mp.mass
	center_of_mass = mp.com
	inertia = mp.inertia


# ======================================================================= physics
func _integrate_forces(st: PhysicsDirectBodyState3D) -> void:
	if is_crashed:
		return
	var dt := st.step
	var gb := st.transform.basis
	var v := st.linear_velocity
	var w := st.angular_velocity
	var com_g := gb * center_of_mass       # offset of CoM from origin (global orientation)
	var pos := st.transform.origin
	var rho := Aero.RHO0
	var wind := Vector3.ZERO
	if world:
		rho = world.density_at(pos)
		wind = world.wind_at(pos)
	if world and not on_ground:
		_storm_push(st, gb, world.push_at(pos))
	var v_air := v - wind
	airspeed = v_air.length()
	ground_speed = Vector2(v.x, v.z).length()
	vertical_speed = v.y
	altitude = pos.y
	agl = pos.y - (maxf(world.height_at(pos.x, pos.z), 0.0) if world else 0.0)
	flight_time += dt
	distance_flown += ground_speed * dt
	_autopilot(dt)
	_auto_trim(st, dt)
	var total_force := Vector3.ZERO
	var lift_up := 0.0
	var any_stall := false
	var body_up := gb.y
	var fwd_axis := -gb.z
	# --- stall protection: pulling stops just short of the stall (a finger on the iPad
	# simply holds the stick back); slowing down too much can still stall the wing
	var pitch_cmd := pitch_in
	if pitch_cmd > 0.0 and _alpha_ratio > 0.75:
		pitch_cmd *= clampf((0.95 - _alpha_ratio) / 0.2, 0.0, 1.0)
	var alpha_ratio := 0.0
	# --- lifting surfaces
	for s in _surfaces:
		var r: Vector3 = gb * (s.pos as Vector3)
		var vp := v_air + w.cross(r - com_g)
		var n := gb * (s.normal as Vector3)
		var f := gb * (s.fwd as Vector3)
		var vf := vp.dot(f)
		var vn := vp.dot(n)
		var v2 := vf * vf + vn * vn
		if v2 < 0.25:
			continue
		var vlen := sqrt(v2)
		var alpha := atan2(-vn, vf)
		var defl := ((pitch_cmd + trim) * float(s.sp) + roll_in * float(s.sr) + yaw_in * float(s.sy)) * MAX_DEFLECTION
		if s.role == "wing":
			alpha += Aero.WING_INCIDENCE
			if vf > 4.0:
				alpha_ratio = maxf(alpha_ratio, alpha / float(s.stall))
		var cl := Aero.lift_coeff(alpha + clampf(defl, -MAX_DEFLECTION, MAX_DEFLECTION), s.cla, s.stall)
		if flaps and s.role == "wing" and _flags.has("flaps") and absf(alpha) < s.stall:
			cl += Aero.FLAP_CL
		if s.role == "wing" and Aero.is_stalled(alpha, s.stall) and vf > 4.0:
			any_stall = true
		var q := 0.5 * rho * v2
		var lift := q * float(s.area) * cl
		var lift_dir := (f * (-vn) + n * vf) / vlen
		var drag_dir := -(f * vf + n * vn) / vlen
		var fi := lift_dir * lift + drag_dir * (q * float(s.area) * float(s.k) * cl * cl)
		st.apply_force(fi, r)
		total_force += fi
		lift_up += fi.dot(body_up)
	stalled = any_stall
	_alpha_ratio = alpha_ratio
	# --- parasitic drag
	var cda := _cda
	if not gear_down:
		cda -= _retract_cda
	if flaps and _flags.has("flaps"):
		cda += Aero.FLAP_DRAG
	if chute_deployed:
		cda += Aero.CHUTE_DRAG
	if airspeed > 0.1:
		var q2 := 0.5 * rho * airspeed * airspeed
		var fd := -v_air / airspeed * q2 * cda
		st.apply_force(fd, gb * _drag_center)
		total_force += fd
	# --- thrust & fuel
	var thrust_sum := 0.0
	var flow := 0.0
	var flow_e := 0.0
	fuel_empty = false
	for e in _engines:
		var dir: Vector3 = gb * (e.dir as Vector3)
		var t := 0.0
		if int(e.get("booster", 0)) > 0:
			if booster_left > 0.0:
				t = float(e.thrust)
		else:
			var has_fuel: bool = (GameState.battery > 0.0) if e.get("electric", false) else (GameState.fuel > 0.0 or test_flight)
			if e.get("electric", false) and test_flight:
				has_fuel = true
			if not has_fuel:
				fuel_empty = true
				continue
			if reverse:
				t = -0.5 * Aero.thrust(e, 0.0, maxf(throttle, 0.5), rho)
			else:
				t = Aero.thrust(e, v_air.dot(dir), throttle, rho)
			var fl := Aero.fuel_flow(e, maxf(throttle, 0.5) if reverse else maxf(throttle, 0.05))
			if e.get("electric", false):
				flow_e += fl
			else:
				flow += fl
		if t != 0.0:
			var ft := dir * t
			st.apply_force(ft, gb * (e.pos as Vector3))
			total_force += ft
			thrust_sum += t
	if booster_left > 0.0:
		booster_left -= dt
	if not test_flight:
		GameState.fuel = maxf(0.0, GameState.fuel - flow * dt)
		GameState.battery = maxf(0.0, GameState.battery - flow_e * dt)
	# --- ground: wheels, skis, floats
	var touching := _ground(st, gb, v, w, com_g, dt)
	wheels_touching = touching
	# --- body contacts (anything but the wheels touching the ground)
	_contacts(st, v)
	_water(st, gb, v, w, com_g)
	# --- g load & structure
	g_load = lift_up / (mass * Aero.G)
	if not on_ground:
		max_g_flight = maxf(max_g_flight, absf(g_load))
	_structure(dt, airspeed)
	_turbulence(st, pos, dt)
	# --- arcade help: gentle roll damping so the plane does not wobble endlessly
	var local_w := gb.inverse() * w
	st.apply_torque(gb * Vector3(0, 0, -local_w.z * inertia.z * 0.6))
	# ... pulling on the runway at take-off speed lifts the nose, even with the main gear far
	# behind the centre of mass (otherwise the plane races on until something breaks)
	if on_ground and wheels_touching > 0 and pitch_in > 0.1 and _v_rotate > 0.0 and airspeed > _v_rotate * 0.95:
		if -gb.z.y < sin(deg_to_rad(5.0)):
			var lw := gb.inverse() * w
			st.apply_torque(gb.x * (pitch_in * (mass * Aero.G * 0.6 + inertia.x * 1.5) - lw.x * inertia.x * 2.0))
	# ... and never over-rotates on the runway: a stalled wing with the tail dragging on the
	# ground would never lift off
	if on_ground and wheels_touching > 0 and airspeed > _v_rotate * 0.6:
		var att := asin(clampf(-gb.z.y, -1.0, 1.0))
		var lw2 := gb.inverse() * w
		if lw2.x > 0.25:
			st.apply_torque(gb.x * -(lw2.x - 0.25) * inertia.x * 8.0)    # rotate smoothly, no snap onto the tail
		if att > _rot_limit:
			st.apply_torque(gb.x * (-(att - _rot_limit) * 12.0 * inertia.x - maxf(lw2.x, 0.0) * inertia.x * 3.0 - mass * Aero.G * 0.3))
	# ... and on the runway the nose wheel resists crosswind weathervaning unless you steer
	if on_ground and wheels_touching > 0 and absf(yaw_in) < 0.1:
		st.apply_torque(gb * Vector3(0, -local_w.y * inertia.y * 4.0, 0))
	if on_ground and touching > 0 and airspeed < 3.0 and throttle < 0.05 and not reverse:
		# parking brake: stop drifting at very low speed
		st.linear_velocity = v.lerp(Vector3(0, v.y, 0), 0.1)


## While the pilot leaves the stick centred in the air, slowly trim out any pitch rate so
## the plane holds its attitude (arcade-friendly; real stability still shows when slowing).
## Locked areas / map edge: yaw the nose round towards `push` and drift the plane back.
func _storm_push(st: PhysicsDirectBodyState3D, gb: Basis, push: Vector3) -> void:
	var k := push.length()
	if k < 0.01:
		return
	var away := push / k
	var fwd := -gb.z
	fwd.y = 0.0
	if fwd.length() < 0.1:
		return
	fwd = fwd.normalized()
	var turn := fwd.cross(away).y                  # >0: target is to the left
	if fwd.dot(away) < 0.0:
		turn = 1.0 if turn >= 0.0 else -1.0        # facing straight in: turn hard
	var av := st.angular_velocity
	st.apply_torque(Vector3.UP * (turn * 0.5 - av.y) * inertia.y * 2.0 * k)
	# keep wings and nose near level so the turn never becomes a spiral dive
	var right := gb.x
	var right_h := Vector3(right.x, 0.0, right.z).normalized()
	var nose := -gb.z
	var nose_h := Vector3(nose.x, 0.08, nose.z).normalized()
	var lvl := right.cross(right_h) * 3.0 + nose.cross(nose_h) * 2.0
	var av_rp := av - Vector3.UP * av.y
	var avg_i := (inertia.x + inertia.z) * 0.5
	st.apply_torque((lvl - av_rp * 1.5) * avg_i * 2.0 * k)
	# bend the flight path itself (the tail would otherwise keep the nose in the airflow)
	var vh := Vector3(st.linear_velocity.x, 0.0, st.linear_velocity.z)
	if vh.length() > 3.0:
		var side := Vector3.UP.cross(vh.normalized())     # points left of the path
		var sgn := 1.0 if side.dot(away) >= 0.0 else -1.0
		if vh.normalized().dot(away) > 0.7:
			sgn = 0.0                                       # already heading out
		st.apply_central_force(side * sgn * vh.length() * 0.3 * mass * k)
	var vel := st.linear_velocity
	if vel.dot(away) < 0.0:
		st.apply_central_force(away * mass * 1.5 * k)      # only pushes while flying inwards
	if stress > 0.8 and vel.length() > 1.0:
		st.apply_central_force(-vel.normalized() * mass * 4.0 * k)   # never break up in the storm


func _auto_trim(st: PhysicsDirectBodyState3D, dt: float) -> void:
	if on_ground or absf(pitch_in) > 0.05 or airspeed < 12.0:
		return
	var local_w := st.transform.basis.inverse() * st.angular_velocity
	trim = clampf(trim - local_w.x * 1.5 * dt, -0.9, 0.9)


func _autopilot(dt: float) -> void:
	if not autopilot or on_ground:
		return
	var b := global_transform.basis
	var heading := atan2(-b.z.x, -b.z.z)
	var bank := asin(clampf(b.x.y, -1.0, 1.0))
	var pitch := asin(clampf(-b.z.y, -1.0, 1.0))
	var target_vs := clampf((ap_alt - altitude) * 0.3, -6.0, 6.0)
	var target_pitch := clampf((target_vs - vertical_speed) * 0.02 + 0.05, -0.25, 0.3)
	pitch_in = clampf((target_pitch - pitch) * 3.0, -0.6, 0.6)
	var dh := wrapf(ap_heading - heading, -PI, PI)
	var target_bank := clampf(-dh * 1.5, -0.5, 0.5)
	roll_in = clampf((target_bank - bank) * -2.5, -0.7, 0.7)


func _ground(st: PhysicsDirectBodyState3D, gb: Basis, v: Vector3, w: Vector3, com_g: Vector3, dt: float) -> int:
	var space := st.get_space_state()
	var touching := 0
	var origin := st.transform.origin
	on_water = false
	for wh in _wheels:
		wh.contact = false
		if wh.broken:
			continue
		if wh.retract and not gear_down and not wh.float:
			continue
		if wh.retract and _gear_anim < 0.95:
			continue
		var top: Vector3 = origin + gb * (wh.top as Vector3)
		var dir: Vector3 = gb * (wh.dir as Vector3)
		var length: float = wh.length
		var reach := length + 0.25
		var hit_pos := Vector3.ZERO
		var hit_n := Vector3.UP
		var dist := INF
		var surface := ""
		var q := PhysicsRayQueryParameters3D.create(top, top + dir * reach, 1)
		var res := space.intersect_ray(q)
		if not res.is_empty():
			dist = top.distance_to(res.position)
			hit_pos = res.position
			hit_n = res.normal
			surface = world.surface_at(hit_pos) if world else "asphalt"
		# water surface at y = 0
		if top.y + dir.y * reach < 0.0 and dir.y < -0.2:
			var dw := -top.y / dir.y
			if dw < dist - 0.02:
				dist = dw
				hit_pos = top + dir * dw
				hit_n = Vector3.UP
				surface = "water"
		if dist > length:
			wh.compress = 0.0
			continue
		var compress := length - dist
		var r := top + dir * dist - origin
		var vc := v + w.cross(r - com_g)
		if surface == "water":
			on_water = true
			if wh.float:
				touching += 1
				wh.contact = true
				_float_force(st, wh, compress, r, vc, gb)
				continue
			# wheels in water: heavy drag, the plane noses over
			st.apply_force(-vc * 300.0, r)
			continue
		touching += 1
		wh.contact = true
		var max_load: float = wh.max_load
		var k := max_load * 0.7 / (length * 0.4)
		var share := mass / maxf(_wheels.size(), 1)
		var c := 2.0 * sqrt(k * share) * 0.7
		var comp_v := -vc.dot(hit_n)
		var fs := maxf(0.0, k * compress + c * comp_v)
		fs = minf(fs, max_load * 3.0)
		# touchdown detection
		if _was_airborne and _airborne_timer > 0.6:
			_was_airborne = false
			last_sink = maxf(0.0, comp_v)
			touched_down.emit.call_deferred(last_sink, surface)
			# a hop on a bumpy runway is no landing: only judge after a real flight
			var real_flight := _air_peak > 1.5
			if real_flight and last_sink > float(wh.max_sink) * 1.7:
				crash(tr("Viel zu harte Landung"))
				return touching
			elif real_flight and last_sink > float(wh.max_sink):
				_break_wheel(wh, tr("Fahrwerk bei harter Landung eingeknickt"))
				continue
		# static overload
		if fs > max_load * 1.9:
			_wheel_overload[wh.uid] = _wheel_overload.get(wh.uid, 0.0) + dt
			if _wheel_overload[wh.uid] > 0.4:
				_break_wheel(wh, tr("Fahrwerk unter Überlast eingeknickt"))
				continue
		else:
			_wheel_overload[wh.uid] = 0.0
		var fn := hit_n * fs
		# friction in the ground plane
		var fwd := (-gb.z - hit_n * (-gb.z).dot(hit_n)).normalized()
		if wh.steer and ground_speed < 25.0:
			fwd = fwd.rotated(hit_n, -yaw_in * deg_to_rad(28.0) * (1.0 - ground_speed / 25.0))
		var lat := hit_n.cross(fwd).normalized()
		var v_f := vc.dot(fwd)
		var v_l := vc.dot(lat)
		var roll_mu := _roll_friction(surface, wh.ski)
		var f_roll := -signf(v_f) * minf(absf(v_f) * 2.0, 1.0) * roll_mu * fs
		if brake and has_brakes and not wh.ski:
			f_roll += -signf(v_f) * minf(absf(v_f) * 1.5, 1.0) * 0.55 * fs
		var lat_mu := 0.35 if (surface == "snow" and wh.ski) else 0.9
		var f_lat := clampf(-v_l * share * 6.0, -lat_mu * fs, lat_mu * fs)
		var f_total := fn + fwd * f_roll + lat * f_lat
		st.apply_force(f_total, r)
		ground_surface = surface
	on_ground = touching > 0
	if on_ground:
		_agl_ground = agl
		_air_peak = 0.0
	else:
		_air_peak = maxf(_air_peak, agl - _agl_ground)
	if not on_ground and not _was_airborne:
		_airborne_timer += dt
		if _airborne_timer > 0.6:
			_was_airborne = true
	elif on_ground:
		if not _was_airborne:
			_airborne_timer = 0.0
		air_time = 0.0
	if not on_ground:
		air_time += dt
		_airborne_timer += dt
	return touching


func _roll_friction(surface: String, ski: bool) -> float:
	if ski:
		match surface:
			"snow": return 0.012
			"water": return 0.2
		return 0.35
	match surface:
		"asphalt": return 0.015
		"dirt": return 0.04
		"grass": return 0.05
		"sand": return 0.12
		"snow": return 0.1
		"rock": return 0.06
	return 0.05


func _float_force(st: PhysicsDirectBodyState3D, wh: Dictionary, compress: float, r: Vector3, vc: Vector3, gb: Basis) -> void:
	var depth := clampf(compress, 0.0, 0.6)
	var buoy: float = float(wh.buoy) * depth / 0.4
	var f := Vector3.UP * buoy - Vector3.UP * vc.y * float(wh.buoy) * 0.12
	# water drag: strong sideways, moderate forward (planing reduces it at speed)
	var fwd := -gb.z
	fwd.y = 0.0
	fwd = fwd.normalized()
	var lat := Vector3.UP.cross(fwd)
	var vf := vc.dot(fwd)
	var vl := vc.dot(lat)
	var plane_f := clampf(1.0 - absf(vf) / 30.0, 0.25, 1.0)
	f += -fwd * vf * float(wh.buoy) * 0.012 * plane_f * depth
	f += -lat * vl * float(wh.buoy) * 0.08 * depth
	f += lat * yaw_in * minf(absf(vf), 8.0) * float(wh.buoy) * 0.004
	if brake:
		f += -fwd * signf(vf) * float(wh.buoy) * 0.05
	st.apply_force(f, r)
	ground_surface = "water"
	on_water = true


func _contacts(st: PhysicsDirectBodyState3D, v: Vector3) -> void:
	var n := st.get_contact_count()
	if n == 0:
		return
	for i in n:
		var nrm := st.get_contact_local_normal(i)
		var vrel := st.get_contact_local_velocity_at_position(i)
		var impact := absf(vrel.dot(nrm))
		var speed := v.length()
		if impact > 4.5 or (speed > 14.0 and impact > 1.5):
			crash(tr("Bruchlandung"))
			return
		on_ground = true


func _water(st: PhysicsDirectBodyState3D, gb: Basis, v: Vector3, w: Vector3, com_g: Vector3) -> void:
	# Any non-float part dipping into the water at speed = crash; slowly = sinking.
	var origin := st.transform.origin
	if origin.y > 12.0:
		return
	for p in design.parts:
		var d := DB.part(p.id)
		if d.has("gear"):
			continue
		var bx: Array = PartGeo.box(p)
		var c: Vector3 = origin + gb * (bx[0] as Transform3D).origin
		var low := c.y - (bx[1] as Vector3).y
		if low < -0.25:
			var has_floats := _wheels.any(func(x): return x.float and not x.broken)
			if v.length() > 6.0 or not has_floats or low < -1.0:
				crash(tr("Ins Wasser gestürzt"))
			return


func _structure(dt: float, spd: float) -> void:
	stress = 0.0
	stress_part = ""
	var worst := {}
	for lim in _part_limits:
		var r := maxf(spd / float(lim.max_speed), absf(g_load) / float(lim.max_g))
		if r > stress:
			stress = r
			stress_part = lim.name
		if r > 1.0:
			lim.timer = float(lim.timer) + dt
			if float(lim.timer) > BREAK_TIME and (worst.is_empty() or r > float(worst.r)):
				worst = {"lim": lim, "r": r}
		else:
			lim.timer = 0.0
	if not worst.is_empty():
		worst.lim.timer = -100.0
		call_deferred("break_part", int(worst.lim.uid))


func _turbulence(st: PhysicsDirectBodyState3D, pos: Vector3, dt: float) -> void:
	turbulence_level = world.turbulence_at(pos) if world else 0.0
	if turbulence_level <= 0.01 or airspeed < 10.0:
		return
	var k := turbulence_level * mass
	st.apply_central_force(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1.2, 1.2), _rng.randf_range(-1, 1)) * k * 2.5)
	st.apply_torque(Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-0.5, 0.5), _rng.randf_range(-1, 1)) * k * 1.2)


# ======================================================================= damage
func _break_wheel(wh: Dictionary, why: String) -> void:
	wh.broken = true
	gear_damaged.emit.call_deferred(why)
	call_deferred("break_part", int(wh.uid))


func break_part(uid: int) -> void:
	var p := design.find(uid)
	if p.is_empty():
		return
	var removed := {uid: true}
	var keep := AircraftBuilder.connected(design, _adj, removed)
	var lost: Array = []
	for q in design.parts:
		if not keep.has(q.uid):
			lost.append(q)
	if not design.cockpit().is_empty() and not keep.has(design.cockpit().uid):
		crash(tr("Cockpit abgerissen"))
		return
	for q in lost:
		_spawn_debris(q)
		design.remove(q.uid)
		GameState.lost_parts.append(q)
		part_broken.emit(q.uid, DB.part(q.id).name)
	EventBus.part_broken.emit(DB.part(p.id).name)
	Sfx.play("crash", 1.6, -6.0)
	var lost_cargo := CargoLogic.validate(design, hold)
	for it in lost_cargo:
		var m := MissionManager.find_active(int(it.mission))
		if not m.is_empty():
			MissionManager.fail(m, tr("Fracht ist mit dem Teil abgestürzt"))
	_adj = AircraftBuilder.adjacency(design)
	_rebuild()


func _spawn_debris(p: Dictionary) -> void:
	var rb := RigidBody3D.new()
	var mi := MeshInstance3D.new()
	mi.mesh = MeshGen.part_mesh(p)      # already rotated/mirrored into aircraft orientation
	mi.transform = Transform3D(PartGeo.rot_basis(p).inverse(), Vector3.ZERO)
	rb.add_child(mi)
	var cs := CollisionShape3D.new()
	var bs := BoxShape3D.new()
	var bx: Array = PartGeo.box(p)
	bs.size = ((bx[1] as Vector3) * 2.0).max(Vector3.ONE * 0.1)
	cs.shape = bs
	var t := Transform3D(PartGeo.rot_basis(p), PartGeo.xform(p).origin)
	cs.transform = t.affine_inverse() * (bx[0] as Transform3D)
	cs.transform.basis = cs.transform.basis.orthonormalized()
	rb.add_child(cs)
	rb.mass = maxf(PartGeo.mass(p), 5.0)
	rb.collision_layer = 4
	rb.collision_mask = 1
	get_parent().add_child(rb)
	rb.global_transform = global_transform * Transform3D(PartGeo.rot_basis(p), t.origin)
	rb.linear_velocity = linear_velocity + Vector3(_rng.randf_range(-3, 3), _rng.randf_range(0, 3), _rng.randf_range(-3, 3))
	rb.angular_velocity = Vector3(_rng.randf_range(-3, 3), _rng.randf_range(-3, 3), _rng.randf_range(-3, 3))
	var timer := get_tree().create_timer(25.0)
	timer.timeout.connect(rb.queue_free)


func crash(reason: String) -> void:
	if is_crashed:
		return
	is_crashed = true
	Sfx.play("crash")
	Sfx.stop_loops()
	crashed.emit.call_deferred(reason)


# ======================================================================= visuals & input helpers
func _process(delta: float) -> void:
	var target := 1.0 if gear_down else 0.0
	_gear_anim = move_toward(_gear_anim, target, delta * 0.8)
	for r in _retract_nodes:
		var n: MeshInstance3D = r.node
		n.visible = _gear_anim > 0.02
		n.scale = Vector3(1, maxf(_gear_anim, 0.02), 1)
	var spin := throttle * 40.0 + airspeed * 0.4
	for p in _props:
		(p as MeshInstance3D).rotate_object_local(Vector3(0, 0, 1), spin * delta)
	for l in _light_nodes:
		(l as SpotLight3D).visible = lights_on
	if _chute_node:
		_chute_node.visible = chute_deployed
	for b in _booster_nodes:
		(b as MeshInstance3D).visible = booster_left > 0.0
		(b as MeshInstance3D).scale = Vector3.ONE * (0.8 + randf() * 0.4)
	if is_crashed:
		_crash_timer += delta
		if _crash_timer > 3.0:
			freeze = true


func toggle_gear() -> void:
	if _retract_nodes.is_empty():
		return
	if on_ground and gear_down:
		return   # never retract on the ground
	gear_down = not gear_down
	Sfx.play("gear")


func deploy_chute() -> bool:
	if not _flags.has("chute") or chute_used:
		return false
	chute_used = true
	if airspeed > 45.0:
		# torn off when opened too fast
		Sfx.play("pop", 0.6)
		return false
	chute_deployed = true
	Sfx.play("pop", 0.8)
	return true


func fire_booster() -> bool:
	if booster_left > 0.0 or _booster_nodes.is_empty() or GameState.has_flag("_booster_used"):
		return false
	booster_left = 6.0
	GameState.flags["_booster_used"] = true
	return true


func has_util(u: String) -> bool:
	return _flags.has(u)


func lowest_point() -> float:
	## Lowest point (aircraft space y) of wheels, floats or skids – for spawning on the ground.
	var low := INF
	for wh in _wheels:
		var b: Vector3 = (wh.top as Vector3) + (wh.dir as Vector3) * (float(wh.length) * 0.92)
		low = minf(low, b.y)
	if low == INF:
		for p in design.parts:
			var bx: Array = PartGeo.box(p)
			low = minf(low, (bx[0] as Transform3D).origin.y - (bx[1] as Vector3).y)
	return low


func cargo_points() -> Array:
	return CargoLogic.mass_points(design, hold)
