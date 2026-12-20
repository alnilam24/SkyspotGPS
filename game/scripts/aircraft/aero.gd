class_name Aero
## Shared, simplified aerodynamics used by the statistics panel AND the live flight model,
## so both always agree.

const RHO0 := 1.225
const SCALE_HEIGHT := 8500.0
const G := 9.81
const FUEL_KG_PER_L := 0.8
## Wings are mounted with a small built-in angle so a level plane already lifts.
const WING_INCIDENCE := 0.05
const FLAP_CL := 0.45
const FLAP_DRAG := 0.35
const CHUTE_DRAG := 7.0


static func air_density(height: float, temp_factor := 1.0) -> float:
	return RHO0 * exp(-maxf(height, 0.0) / SCALE_HEIGHT) * temp_factor


## Lift coefficient over angle of attack (radians): linear up to the stall angle, then a
## sharp drop that settles at a flat-plate-like value.
static func lift_coeff(alpha: float, cla: float, stall: float) -> float:
	var a := absf(alpha)
	var s := signf(alpha)
	var clmax := cla * stall
	if a <= stall:
		return cla * alpha
	var drop := 0.3   # radians over which lift collapses
	if a <= stall + drop:
		return s * lerpf(clmax, clmax * 0.45, (a - stall) / drop)
	# beyond: flat plate, fades to zero at 90°
	var plate := clmax * 0.45 * cos(clampf((a - stall - drop) / (PI * 0.5 - stall - drop), 0.0, 1.0) * PI * 0.5)
	return s * plate


static func is_stalled(alpha: float, stall: float) -> bool:
	return absf(alpha) > stall


## Thrust of one engine (N) along its axis.
static func thrust(eng: Dictionary, airspeed: float, throttle: float, rho: float) -> float:
	if throttle <= 0.0:
		return 0.0
	var t0 := float(eng.thrust)
	var dens := rho / RHO0
	if eng.get("booster", 0) > 0:
		return t0 * throttle
	if eng.get("jet", false):
		return t0 * throttle * pow(dens, 0.7) * (1.0 + 0.15 * maxf(airspeed, 0.0) / 100.0)
	var vmax := maxf(float(eng.vmax), 1.0)
	var r := maxf(airspeed, 0.0) / vmax
	return t0 * throttle * dens * maxf(0.0, 1.0 - 0.8 * r * r)


## Fuel use in litres (or kWh for electric) per second.
static func fuel_flow(eng: Dictionary, throttle: float) -> float:
	return float(eng.get("fuel_use", 0.0)) * clampf(absf(throttle), 0.0, 1.0)


## Total drag (N) in steady level flight at speed v for given aerodynamic summary.
## sum: {cda, lift_area, ka (Σ area·k), mass}
static func level_drag(sum: Dictionary, v: float, rho: float, extra_cda := 0.0) -> float:
	var q := 0.5 * rho * v * v
	if q < 1e-3:
		return 0.0
	var parasite := q * (float(sum.cda) + extra_cda)
	var la := maxf(float(sum.lift_area), 0.01)
	var cl := float(sum.mass) * G / (q * la)
	var induced := q * float(sum.ka) * cl * cl
	return parasite + induced


## Speed where thrust equals drag at the given throttle (bisection). 0 if it never flies level.
static func equilibrium_speed(sum: Dictionary, engines: Array, throttle: float, rho: float, v_min: float) -> float:
	var best := 0.0
	var v := maxf(v_min, 5.0)
	while v < 400.0:
		var t := 0.0
		for e in engines:
			t += thrust(e, v, throttle, rho)
		if t >= level_drag(sum, v, rho):
			best = v
		elif best > 0.0:
			break
		v += 1.0
	return best
