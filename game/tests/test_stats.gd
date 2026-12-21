extends "res://tests/test_case.gd"
## Statistics of aircraft designs.


func _starter() -> AircraftDesign:
	return AircraftDesign.from_dict(DB.presets.starter.design)


func test_starter_has_sensible_numbers() -> void:
	fresh_game()
	var s := AircraftStats.compute(_starter())
	check(s.mass_empty > 350.0 and s.mass_empty < 650.0, "Leermasse %.0f" % s.mass_empty)
	check(s.mass_full > s.mass_empty, "vollgetankt schwerer")
	check(s.v_takeoff > 18.0 and s.v_takeoff < 35.0, "Abhebegeschwindigkeit %.1f m/s" % s.v_takeoff)
	check(s.v_max > s.v_takeoff, "fliegt schneller als Abhebegeschwindigkeit")
	var vlim := 999.0
	for p in _starter().parts:
		vlim = minf(vlim, float(DB.part(p.id).get("max_speed", 999.0)))
	check(s.v_max < vlim * 0.85, "Vollgas im Geradeausflug bricht nichts (v_max %.1f, Grenze %.1f m/s)" % [s.v_max, vlim])
	check(s.v_cruise > 0.0 and s.v_cruise <= s.v_max, "Reisegeschwindigkeit")
	check(s.range_km > 5.0 and s.range_km < 30.0, "Reichweite %.1f km" % s.range_km)
	check(s.com.z < s.col.z, "Schwerpunkt vor Auftriebsmittelpunkt (%.2f / %.2f)" % [s.com.z, s.col.z])
	check(s.warnings.is_empty(), "keine Warnungen: %s" % [s.warnings])
	check_eq(s.parts, 13, "Teile")


func test_warnings_for_empty_parts() -> void:
	fresh_game()
	var d := AircraftDesign.new()
	d.add("ck_open", Vector3.ZERO)
	var s := AircraftStats.compute(d)
	check("Kein Fahrwerk" in s.warnings, "Warnung Fahrwerk")
	check("Kein Motor" in s.warnings, "Warnung Motor")
	check("Keine Flügel" in s.warnings, "Warnung Flügel")
	check("Kein Leitwerk – kaum steuerbar" in s.warnings, "Warnung Leitwerk")


func test_cog_behind_lift_warns() -> void:
	fresh_game()
	var d := _starter()
	# heavy engine far behind the tail
	d.add("eng_radial", Vector3(0, 0, 7.0))
	d.add("eng_radial", Vector3(0, 0.5, 8.0))
	var s := AircraftStats.compute(d)
	check("Schwerpunkt hinter Auftriebsmittelpunkt – instabil" in s.warnings, "Instabil-Warnung: %s" % [s.warnings])


func test_too_heavy() -> void:
	fresh_game()
	var d := _starter()
	for i in 10:
		d.add("fus_cargo_l", Vector3(0, -1.5, 0.5))
	var s := AircraftStats.compute(d)
	check("Zu schwer zum Abheben" in s.warnings, "zu schwer: %s" % [s.warnings])


func test_cargo_shifts_mass() -> void:
	fresh_game()
	var d := _starter()
	var a := AircraftStats.compute(d)
	var b := AircraftStats.compute(d, {"cargo": [{"kg": 200.0, "pos": Vector3(0, 0, 4.0)}]})
	check_near(b.mass - a.mass, 200.0, "Frachtmasse", 0.01)
	check(b.com.z > a.com.z, "Schwerpunkt wandert nach hinten")
	check(b.v_takeoff > a.v_takeoff, "schwerer = schneller abheben")


func test_mirrored_wings_symmetric() -> void:
	fresh_game()
	var d := _starter()
	var s := AircraftStats.compute(d)
	check_near(s.com.x, 0.0, "Schwerpunkt mittig", 0.01)
	check_near(s.col.x, 0.0, "Auftrieb mittig", 0.01)


func test_stretch_scales_volume() -> void:
	fresh_game()
	var d := AircraftDesign.new()
	var p := d.add("fus_cargo", Vector3.ZERO)
	var v1 := PartGeo.cargo_vol(p)
	p.params = {"len": 2.0}
	var v2 := PartGeo.cargo_vol(p)
	check_near(v2, v1 * 2.0, "Laderaum verdoppelt", 1.01)
	p.params = {"len": 1.0, "taper": 0.5}
	check(PartGeo.cargo_vol(p) < v1, "Verjüngung verkleinert Laderaum")


func test_blueprint_code_roundtrip() -> void:
	fresh_game()
	var d := _starter()
	d.name = "Testflieger"
	var code := d.to_code()
	check(code.begins_with("WW1:"), "Präfix")
	var e := AircraftDesign.from_code(code)
	check(e != null, "Code lesbar")
	if e:
		check_eq(e.count(), d.count(), "Teilezahl")
		check_eq(e.name, "Testflieger", "Name")
		check_near(AircraftStats.compute(e).mass_empty, AircraftStats.compute(d).mass_empty, "Masse gleich", 0.01)
	check(AircraftDesign.from_code("Quatsch") == null, "ungültiger Code")


func _edit(f: Callable) -> AircraftDesign:
	var dd: Dictionary = DB.presets.starter.design.duplicate(true)
	for p in dd.parts:
		f.call(p)
	return AircraftDesign.from_dict(dd)


func test_ground_checks() -> void:
	fresh_game()
	# main gear in front of the centre of mass, nothing behind: sits on its tail
	var d := _edit(func(p): if p.id == "gear_fixed": p.pos[2] = 0.2)
	check(AircraftStats.compute(d).warnings.any(func(w): return w.begins_with("Kippt")), "Kipp-Warnung")
	# engine turned round
	d = _edit(func(p): if p.id == "eng_piston": p.rot = [0, 1, 0, 0])
	check("Ein Motor zeigt nicht nach vorn" in AircraftStats.compute(d).warnings, "Motor-Richtung")
	# main gear upside down
	d = _edit(func(p): if p.id == "gear_fixed": p.rot = [0, 0, 1, 0])
	check("Ein Fahrwerk zeigt nicht nach unten" in AircraftStats.compute(d).warnings, "Fahrwerk-Richtung")
	# elevator at the wing: no lever arm
	d = _edit(func(p): if p.id == "t_h_wood": p.pos[2] = 1.0)
	check("Höhenleitwerk zu nah am Schwerpunkt – weiter nach hinten" in AircraftStats.compute(d).warnings, "Hebelarm Höhenleitwerk")
	# the starter itself stands fine
	var g := GroundCheck.analyze(_starter(), AircraftStats.compute(_starter()))
	check(g.issues.is_empty(), "Spatz steht sauber: %s" % [g.issues])
	check(absf(g.stance) < 3.0, "Spatz steht waagerecht (%.1f°)" % g.stance)
