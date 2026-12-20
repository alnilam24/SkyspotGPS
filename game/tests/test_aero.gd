extends "res://tests/test_case.gd"
## Shared aerodynamics.


func test_lift_curve_and_stall() -> void:
	var cla := 5.4
	var stall := deg_to_rad(15.0)
	check_near(Aero.lift_coeff(0.0, cla, stall), 0.0, "kein Auftrieb bei 0°")
	check(Aero.lift_coeff(deg_to_rad(10), cla, stall) > Aero.lift_coeff(deg_to_rad(5), cla, stall), "steigt linear")
	var peak := Aero.lift_coeff(stall, cla, stall)
	var after := Aero.lift_coeff(stall + deg_to_rad(10), cla, stall)
	check(after < peak * 0.75, "Strömungsabriss: starker Abfall (%.2f -> %.2f)" % [peak, after])
	check_near(Aero.lift_coeff(-deg_to_rad(5), cla, stall), -Aero.lift_coeff(deg_to_rad(5), cla, stall), "symmetrisch")
	check(Aero.is_stalled(deg_to_rad(16), stall), "Abriss erkannt")


func test_density_drops_with_height() -> void:
	check_near(Aero.air_density(0.0), 1.225, "Meereshöhe")
	check(Aero.air_density(2000.0) < Aero.air_density(500.0), "dünner in der Höhe")
	check(Aero.air_density(0.0, 0.88) < Aero.air_density(0.0), "Hitze = dünnere Luft")


func test_prop_thrust_falls_with_speed() -> void:
	var e := {"thrust": 2600.0, "vmax": 72.0}
	var t0 := Aero.thrust(e, 0.0, 1.0, 1.225)
	check_near(t0, 2600.0, "Standschub")
	check(Aero.thrust(e, 60.0, 1.0, 1.225) < t0 * 0.6, "weniger Schub bei Tempo")
	check_near(Aero.thrust(e, 0.0, 0.5, 1.225), 1300.0, "halbes Gas")
	var j := {"thrust": 15000.0, "vmax": 0.0, "jet": true}
	check(Aero.thrust(j, 200.0, 1.0, 1.225) > Aero.thrust(j, 0.0, 1.0, 1.225), "Jet zieht bei Tempo")


func test_fuel_flow() -> void:
	var e := {"fuel_use": 0.3}
	check_near(Aero.fuel_flow(e, 1.0), 0.3, "Vollgas")
	check_near(Aero.fuel_flow(e, 0.5), 0.15, "halbes Gas")
	check_near(Aero.fuel_flow(e, 0.0), 0.0, "Leerlauf")
