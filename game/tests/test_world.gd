extends "res://tests/test_case.gd"
## World map, locked areas and the archipelago edge.


func test_map_bakes_islands() -> void:
	fresh_game()
	var t := Terrain.new()
	var done := false
	for i in 400:
		if MapUI.bake_step(t, 50.0):
			done = true
			break
	check(done, "Karte fertig gezeichnet")
	check(MapUI.baked(), "Karte gilt als fertig")
	var img: Image = MapUI._img
	var half := MapUI.world_half()
	var px := func(x: float, z: float) -> Color:
		return img.get_pixel(int((x + half) / (half * 2.0) * MapUI.RES), int((z + half) / (half * 2.0) * MapUI.RES))
	var sea: Color = px.call(-7500.0, 7500.0)
	var home: Color = px.call(300.0, 300.0)
	check(sea.b > sea.r, "Meer ist blau")
	check(home.g > home.b, "Startinsel ist grün")


func test_map_coordinates_roundtrip() -> void:
	fresh_game()
	var m := MapUI.new()
	m.setup(Terrain.new(), {"pos": Vector3(100, 50, -200), "heading": 0.3})
	m._view = Control.new()
	m._view.size = Vector2(800, 600)
	m.zoom = 0.1
	var w := Vector2(1234, -567)
	check((m.s2w(m.w2s(w)) - w).length() < 0.01, "Welt → Bildschirm → Welt")
	check(m.w2s(Vector2(100, -200)).distance_to(Vector2(400, 300)) < 0.01, "Flugzeug in der Mitte")
	m._view.free()
	m.free()


func test_locked_islands_need_research() -> void:
	fresh_game()
	check(GameState.islands_unlocked.has("home"), "Startinsel offen")
	check(not GameState.islands_unlocked.has("forest"), "Waldinsel gesperrt")
	var rid := MapUI.island_research("forest")
	check(rid != "", "Forschung für die Waldinsel bekannt")
	Research.apply(rid)
	check(GameState.islands_unlocked.has("forest"), "nach Forschung frei")


func test_edge_and_storm() -> void:
	fresh_game()
	var w := World.new()
	check_eq(w.edge_factor(Vector3(0, 100, 0)), 0.0, "Mitte ohne Randwind")
	check(w.edge_factor(Vector3(7950, 100, 0)) > 0.9, "am Rand voll")
	var isl: Dictionary = DB.islands.forest
	var c: Array = isl.center
	check(not w.storm_at(Vector3(c[0], 200, c[1])).is_empty(), "Sturm über gesperrter Insel")
	check(w.storm_at(Vector3(0, 200, 0)).is_empty(), "kein Sturm über der Startinsel")
	w._markers.free()
	w.free()
