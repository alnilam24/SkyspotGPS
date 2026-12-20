class_name Terrain
extends RefCounted
## Pure terrain functions for the archipelago (height, surface, colour). Deterministic and
## independent of any scene, so it is testable headless and shared by mesh, collision and AGL.

var sea_floor := -30.0
var islands: Array = []      # island dicts from DB plus runtime noise
var _noise := {}             # island id -> FastNoiseLite
var _detail := FastNoiseLite.new()


func _init() -> void:
	sea_floor = float(DB.world.get("sea_floor", -30))
	_detail.seed = 99
	_detail.frequency = 0.02
	for isl in DB.islands.values():
		islands.append(isl)
		var n := FastNoiseLite.new()
		n.seed = int(isl.seed)
		n.frequency = 1.0
		n.fractal_octaves = 4
		_noise[isl.id] = n


func island_at(x: float, z: float) -> Dictionary:
	## Nearest island whose influence covers the point.
	var best := {}
	var bd := INF
	for isl in islands:
		var c: Array = isl.center
		var d := Vector2(x - c[0], z - c[1]).length() / float(isl.radius)
		if d < 1.35 and d < bd:
			bd = d
			best = isl
	return best


func height(x: float, z: float) -> float:
	var h := sea_floor
	for isl in islands:
		var c: Array = isl.center
		var r := float(isl.radius)
		if absf(x - c[0]) > r * 1.35 or absf(z - c[1]) > r * 1.35:
			continue
		h = maxf(h, island_height(isl, x, z))
	return h


func island_height(isl: Dictionary, x: float, z: float) -> float:
	var c: Array = isl.center
	var r := float(isl.radius)
	var dx := x - float(c[0])
	var dz := z - float(c[1])
	var d := sqrt(dx * dx + dz * dz) / r
	if d > 1.35:
		return sea_floor
	var n: FastNoiseLite = _noise[isl.id]
	var ang := atan2(dz, dx)
	var coast := n.get_noise_2d(cos(ang) * 1.3 + 50.0, sin(ang) * 1.3 + 50.0)
	var dn := d / (1.0 + 0.22 * coast)
	var shape := 1.0 - smoothstep(0.6, 1.0, dn)
	var H := float(isl.height)
	var land := 3.0
	match isl.biome:
		"green":
			var hills := n.get_noise_2d(x * 0.0014, z * 0.0014) * 0.5 + 0.5
			land = 4.0 + hills * H * (1.0 - dn * 0.5)
		"forest":
			var ridge := 1.0 - absf(n.get_noise_2d(x * 0.0011, z * 0.0011))
			var core := clampf(1.0 - dn * 0.9, 0.0, 1.0)
			land = 6.0 + pow(ridge, 2.2) * H * core + n.get_noise_2d(x * 0.004, z * 0.004) * 25.0 * core
		"desert":
			var dunes := n.get_noise_2d(x * 0.003, z * 0.0015) * 0.5 + 0.5
			var mesa := smoothstep(0.25, 0.32, n.get_noise_2d(x * 0.0009 + 7.0, z * 0.0009))
			land = 4.0 + dunes * 22.0 * shape + mesa * H * (1.0 - dn * 0.6)
		"snow":
			var ridge2 := 1.0 - absf(n.get_noise_2d(x * 0.0012, z * 0.0012))
			var core2 := clampf(1.0 - dn, 0.0, 1.0)
			land = 6.0 + pow(ridge2, 1.8) * H * pow(core2, 0.8)
		"volcano":
			var cone := H * pow(clampf(1.0 - dn, 0.0, 1.0), 1.7)
			var crater := maxf(0.0, (0.13 - dn) / 0.13) * H * 0.32
			land = 4.0 + cone - crater + n.get_noise_2d(x * 0.005, z * 0.005) * 14.0
		"rock":
			land = 5.0 + H * clampf(1.0 - dn, 0.0, 1.0) + n.get_noise_2d(x * 0.02, z * 0.02) * 6.0
		"sea":
			return sea_floor
	var h := lerpf(sea_floor, land, shape)
	# rivers
	var river: Array = isl.get("river", [])
	if not river.is_empty():
		var rd := _dist_polyline(Vector2(x, z), river)
		if rd < 45.0:
			h = minf(h, lerpf(-3.0, h, smoothstep(12.0, 45.0, rd)))
	# airports: flatten runways (land) or dig a basin (water)
	for ap in isl.get("airports", []):
		var b := runway_blend(ap, x, z, 70.0, 130.0)
		if b <= 0.0:
			continue
		if ap.surface == "water":
			h = lerpf(h, minf(h, -7.0), b)
		else:
			h = lerpf(h, float(ap.elev), b)
	# small flat pads for features
	for f in isl.get("features", []):
		var fp: Array = f.pos
		var fd := Vector2(x - fp[0], z - fp[1]).length()
		var rad := 70.0 if f.type in ["village", "farm"] else 40.0
		if f.type in ["platform", "pier"]:
			continue
		if fd < rad * 2.0 and h > 1.0:
			var target := _feature_height(isl, f)
			h = lerpf(h, target, (1.0 - smoothstep(rad, rad * 2.0, fd)) * 0.85)
	return h


var _feature_cache := {}


func _feature_height(isl: Dictionary, f: Dictionary) -> float:
	var key := "%s_%s_%s" % [isl.id, f.pos[0], f.pos[1]]
	if not _feature_cache.has(key):
		# height of the raw terrain at the feature centre (without the pad itself)
		var fp: Array = f.pos
		var tmp: Array = isl.get("features", [])
		isl["features"] = []
		var hh := maxf(island_height(isl, fp[0], fp[1]), 3.0)
		isl["features"] = tmp
		_feature_cache[key] = hh
	return _feature_cache[key]


## 1 inside the runway rectangle (+margin), fading to 0 over `fade` metres.
static func runway_blend(ap: Dictionary, x: float, z: float, margin: float, fade: float) -> float:
	var uv := runway_uv(ap, x, z)
	var hu := float(ap.length) * 0.5 + margin
	var hv := float(ap.width) * 0.5 + margin * 0.6
	var du := maxf(absf(uv.x) - hu, 0.0)
	var dv := maxf(absf(uv.y) - hv, 0.0)
	var dist := sqrt(du * du + dv * dv)
	return 1.0 - smoothstep(0.0, fade, dist)


## Runway-local coordinates: x along the runway (heading), y across.
static func runway_uv(ap: Dictionary, x: float, z: float) -> Vector2:
	var p: Array = ap.pos
	var a := deg_to_rad(float(ap.heading))
	var dir := Vector2(sin(a), -cos(a))
	var side := Vector2(cos(a), sin(a))
	var rel := Vector2(x - float(p[0]), z - float(p[1]))
	return Vector2(rel.dot(dir), rel.dot(side))


static func runway_dir(ap: Dictionary) -> Vector3:
	var a := deg_to_rad(float(ap.heading))
	return Vector3(sin(a), 0, -cos(a))


func on_runway(x: float, z: float) -> Dictionary:
	for ap in DB.airports.values():
		var uv := runway_uv(ap, x, z)
		if absf(uv.x) <= float(ap.length) * 0.5 + 5.0 and absf(uv.y) <= float(ap.width) * 0.5 + 3.0:
			return ap
	return {}


func surface(x: float, z: float, h: float) -> String:
	var ap := on_runway(x, z)
	if not ap.is_empty():
		return ap.surface
	if h <= 0.05:
		return "water"
	var isl := island_at(x, z)
	if isl.is_empty():
		return "sand"
	if h < 4.5:
		return "sand"
	match isl.biome:
		"desert": return "sand"
		"snow": return "snow"
		"volcano", "rock": return "rock"
		"forest":
			return "snow" if h > 430.0 else "grass"
	return "grass"


func color(x: float, z: float, h: float, slope: float) -> Color:
	var isl := island_at(x, z)
	var biome: String = isl.get("biome", "sea")
	if h < 0.0:
		# underwater: shallow sand fading into deep blue under the transparent water
		return Pal.SAND.lerp(Pal.WATER_DEEP, clampf(-h / 18.0, 0.0, 1.0))
	if h < 3.5:
		return Pal.SAND_LIGHT if biome != "volcano" else Pal.STONE.darkened(0.3)
	var n := _detail.get_noise_2d(x, z) * 0.5 + 0.5
	var c := Pal.MOSS
	match biome:
		"green":
			c = Pal.MOSS.lerp(Color("9cc06a"), n * 0.7)
			for f in isl.get("features", []):
				if f.type == "farm":
					var fp: Array = f.pos
					var d := Vector2(x - fp[0], z - fp[1])
					if d.length() < 240.0 and d.length() > 50.0:
						var stripe := int(floor((d.x * 0.7 + d.y * 0.7) / 30.0)) % 3
						c = [Color("e3c66a"), Color("a8c96f"), Color("c9a36a")][absi(stripe)]
		"forest":
			c = Pal.MOSS_DARK.lerp(Pal.MOSS, n * 0.6)
			if h > 330.0:
				c = c.lerp(Pal.STONE, smoothstep(330.0, 420.0, h))
			if h > 430.0:
				c = Pal.SNOW
		"desert":
			c = Pal.SAND.lerp(Color("e8b77a"), n * 0.8)
			if slope > 0.45:
				c = Color("c98d5a")
		"snow":
			c = Pal.SNOW.lerp(Pal.ICE, n * 0.6)
			if slope > 0.6:
				c = Pal.SLATE.lightened(0.2)
		"volcano":
			c = Pal.LAVA.lerp(Pal.STONE.darkened(0.2), n * 0.6)
			if h < 160.0:
				c = Pal.MOSS_DARK.lerp(Pal.LAVA, smoothstep(60.0, 160.0, h))
			var cc: Array = isl.center
			if Vector2(x - cc[0], z - cc[1]).length() < float(isl.radius) * 0.1:
				c = Pal.EMBER.darkened(0.2)
		"rock":
			c = Pal.STONE.lerp(Pal.MOSS, n * 0.4)
	if slope > 0.75 and biome != "snow":
		c = c.lerp(Pal.STONE, 0.6)
	return c


static func _dist_polyline(p: Vector2, pts: Array) -> float:
	var best := INF
	for i in pts.size() - 1:
		var a := Vector2(pts[i][0], pts[i][1])
		var b := Vector2(pts[i + 1][0], pts[i + 1][1])
		var ab := b - a
		var t := clampf((p - a).dot(ab) / ab.length_squared(), 0.0, 1.0)
		best = minf(best, p.distance_to(a + ab * t))
	return best


## Temperature factor for air density (hot desert = thin air), blended near islands.
func temp_factor(x: float, z: float) -> float:
	var isl := island_at(x, z)
	if isl.is_empty():
		return 1.0
	var c: Array = isl.center
	var d := Vector2(x - c[0], z - c[1]).length() / float(isl.radius)
	return lerpf(float(isl.temp), 1.0, smoothstep(0.9, 1.35, d))
