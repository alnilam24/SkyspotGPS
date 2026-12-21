class_name AircraftStats
## Static values for the live statistics panel, loading preview, map range circle and the
## balancing script. Pure computation on an AircraftDesign.

## opts: fuel_frac (0..1, default 1), cargo (Array of {kg, pos:Vector3}), rho, flaps (bool)
static func compute(design: AircraftDesign, opts := {}) -> Dictionary:
	var fuel_frac := float(opts.get("fuel_frac", 1.0))
	var cargo: Array = opts.get("cargo", [])
	var rho := float(opts.get("rho", Aero.RHO0))
	var s := {
		"parts": design.count(), "mass_empty": 0.0, "mass_full": 0.0, "mass": 0.0,
		"com": Vector3.ZERO, "col": Vector3.ZERO, "has_lift": false,
		"cda": 0.0, "lift_area": 0.0, "ka": 0.0, "lift_capacity": 0.0,
		"thrust": 0.0, "twr": 0.0, "fuel": 0.0, "battery": 0.0, "flow_cruise": 0.0,
		"cargo_vol": 0.0, "cargo_kg": 0.0, "cargo_mass": 0.0, "seats": 0, "passengers": 0,
		"price": design.total_price(), "max_speed_struct": 999.0, "weakest": "",
		"v_takeoff": 0.0, "v_cruise": 0.0, "v_max": 0.0, "range_km": 0.0, "endurance": 0.0,
		"ld": 0.0, "warnings": [], "engines": [], "has_brakes": false, "gear_load": 0.0,
		"has_flaps": false, "has_chute": false, "has_drop": false, "has_weather": false,
		"has_light": false, "has_float": false, "has_ski": false, "has_retract": false,
		"thrust_axis_y": 0.0, "electric": false,
	}
	if design.count() == 0:
		s.warnings.append("Noch keine Teile")   # i18n
		return s
	var m_sum := 0.0
	var m_pos := Vector3.ZERO
	var fuel_cap := 0.0
	var lift_w := 0.0
	var lift_pos := Vector3.ZERO
	var has_gear := false
	var has_vtail := false
	var has_htail := false
	var htail_z := []
	var thrust_pos := Vector3.ZERO
	for p in design.parts:
		var d := DB.part(p.id)
		var pm := PartGeo.mass(p)
		var t := PartGeo.xform(p)
		var bx: Array = PartGeo.box(p)
		var center: Vector3 = (bx[0] as Transform3D).origin
		m_sum += pm
		m_pos += center * pm
		s.cda += PartGeo.drag(p)
		var f := PartGeo.fuel(p)
		fuel_cap += f
		s.battery += PartGeo.battery(p)
		if f > 0.0:
			var fm := f * Aero.FUEL_KG_PER_L * fuel_frac
			m_sum += fm
			m_pos += center * fm
		s.cargo_vol += PartGeo.cargo_vol(p)
		s.cargo_kg += PartGeo.cargo_kg(p)
		s.seats += int(d.get("seats", 0))
		s.passengers += int(d.get("passengers", 0))
		s.cda -= float(d.get("drag_reduce", 0.0))
		var ms := float(d.get("max_speed", 999.0))
		if ms < s.max_speed_struct:
			s.max_speed_struct = ms
			s.weakest = d.name
		for surf in PartGeo.surfaces(p):
			var horiz := absf((surf.normal as Vector3).y)
			# a tail surface only counts when it is mounted the right way round
			if surf.role == "vtail":
				if absf((surf.normal as Vector3).x) > 0.5:
					has_vtail = true
				continue
			if surf.role == "vee":
				has_vtail = true
				has_htail = true
			if (surf.role == "htail" or surf.role == "canard") and horiz > 0.5:
				has_htail = true
				htail_z.append((surf.pos as Vector3).z)
			var la: float = surf.area * horiz
			s.lift_area += la
			s.ka += la * surf.k
			s.lift_capacity += la * surf.cla * surf.stall
			s.has_lift = true
			var wgt: float = la * surf.cla
			# Tail surfaces sit in the wing downwash: they count less for lift, but they
			# still move the neutral point, which is what stability is about.
			lift_w += wgt
			lift_pos += (surf.pos as Vector3) * wgt
		if d.has("engine"):
			var e := PartGeo.engine(p)
			s.engines.append(e)
			if e.get("booster", 0) == 0:
				s.thrust += float(e.thrust)
				thrust_pos += (e.pos as Vector3) * float(e.thrust)
			if e.get("electric", false):
				s.electric = true
		if d.has("gear"):
			has_gear = true
			var g: Dictionary = d.gear
			s.gear_load += float(g.max_load)
			if g.float: s.has_float = true
			if g.ski: s.has_ski = true
			if g.retract: s.has_retract = true
		match d.get("util", ""):
			"flaps": s.has_flaps = true
			"chute": s.has_chute = true
			"drop": s.has_drop = true
			"weather": s.has_weather = true
			"light": s.has_light = true
	s.cda = maxf(s.cda, 0.02)
	s.fuel = fuel_cap
	s.mass_empty = 0.0
	for p in design.parts:
		s.mass_empty += PartGeo.mass(p)
	s.mass_full = s.mass_empty + fuel_cap * Aero.FUEL_KG_PER_L
	for c in cargo:
		m_sum += float(c.kg)
		m_pos += (c.pos as Vector3) * float(c.kg)
		s.cargo_mass += float(c.kg)
	s.mass = m_sum
	s.com = m_pos / maxf(m_sum, 0.001)
	if lift_w > 0.0:
		s.col = lift_pos / lift_w
	if s.thrust > 0.0:
		s.thrust_axis_y = (thrust_pos / s.thrust).y - s.com.y
	s.twr = s.thrust / (s.mass * Aero.G)
	# Speeds
	var cl_to := 0.0
	if s.lift_area > 0.0:
		cl_to = s.lift_capacity / s.lift_area * 0.8 + (Aero.FLAP_CL if s.has_flaps else 0.0)
		s.v_takeoff = sqrt(2.0 * s.mass * Aero.G / (rho * s.lift_area * maxf(cl_to, 0.05)))
	var non_booster: Array = s.engines.filter(func(e): return e.get("booster", 0) == 0)
	var fuel_ok: bool = (fuel_cap > 0.0 and non_booster.any(func(e): return not e.get("electric", false))) \
		or (s.battery > 0.0 and non_booster.any(func(e): return e.get("electric", false)))
	if s.lift_area > 0.0 and not non_booster.is_empty():
		var aero := {"cda": s.cda, "lift_area": s.lift_area, "ka": s.ka, "mass": s.mass}
		s.v_max = Aero.equilibrium_speed(aero, non_booster, 1.0, rho, s.v_takeoff)
		s.v_cruise = Aero.equilibrium_speed(aero, non_booster, 0.7, rho, s.v_takeoff)
		if s.v_cruise > 0.0:
			var lift: float = s.mass * Aero.G
			s.ld = lift / maxf(Aero.level_drag(aero, s.v_cruise, rho), 1.0)
	var flow := 0.0
	var flow_e := 0.0
	for e in non_booster:
		if e.get("electric", false):
			flow_e += Aero.fuel_flow(e, 0.7)
		else:
			flow += Aero.fuel_flow(e, 0.7)
	s.flow_cruise = flow + flow_e
	if s.v_cruise > 0.0 and fuel_ok:
		var t_fuel: float = INF if flow <= 0.0 else fuel_cap * fuel_frac / flow
		var t_bat: float = INF if flow_e <= 0.0 else s.battery / flow_e
		s.endurance = minf(t_fuel, t_bat)
		if is_inf(s.endurance):
			s.endurance = 0.0
		s.range_km = s.endurance * s.v_cruise / 1000.0
	s.has_brakes = has_gear and GameState.has_flag("brakes")
	_warnings(design, s, has_gear, has_vtail, has_htail, fuel_ok, non_booster)
	if has_htail and not htail_z.is_empty():
		var lever := 0.0
		for z in htail_z:
			lever += absf(float(z) - (s.com as Vector3).z)
		if lever / htail_z.size() < 1.5:
			s.warnings.append("Höhenleitwerk zu nah am Schwerpunkt – weiter nach hinten")  # i18n
	return s


static func _warnings(design: AircraftDesign, s: Dictionary, has_gear: bool, has_vtail: bool, has_htail: bool, fuel_ok: bool, engines: Array) -> void:
	var w: Array = s.warnings
	if design.cockpit().is_empty():
		w.append("Kein Cockpit")  # i18n
	if not has_gear:
		w.append("Kein Fahrwerk")  # i18n
	if not s.has_lift:
		w.append("Keine Flügel")  # i18n
	if not has_htail or not has_vtail:
		w.append("Kein Leitwerk – kaum steuerbar")  # i18n
	if engines.is_empty():
		w.append("Kein Motor")  # i18n
	elif not fuel_ok:
		w.append("Kein Treibstoff / Akku für die Motoren")  # i18n
	if s.has_lift and not engines.is_empty():
		if s.v_max <= 0.0 or s.v_takeoff > s.v_max:
			w.append("Zu schwer zum Abheben")  # i18n
		var dz: float = (s.com as Vector3).z - (s.col as Vector3).z    # +z = backwards
		if dz > 0.05:
			w.append("Schwerpunkt hinter Auftriebsmittelpunkt – instabil")  # i18n
		elif dz < -1.2:
			w.append("Schwerpunkt weit vorn – Höhenruder wird schwer")  # i18n
		if s.v_takeoff > s.max_speed_struct * 0.9:
			w.append("Abhebegeschwindigkeit nahe der Strukturgrenze")  # i18n
	if has_gear and s.gear_load < s.mass * Aero.G * 1.2:
		w.append("Fahrwerk zu schwach für dieses Gewicht")  # i18n
	if has_gear:
		for issue in GroundCheck.analyze(design, s).issues:
			w.append(issue)
	if design.count() > AircraftDesign.MAX_PARTS:
		w.append("Zu viele Teile")  # i18n
