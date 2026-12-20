extends "res://tests/test_case.gd"
## Hangar editor model: snapping, mirror mode, money, undo/redo, edits.


func _model() -> EditorModel:
	fresh_game()
	GameState.money = 100000
	var m := EditorModel.new(AircraftDesign.new())
	return m


func _place(m: EditorModel, id: String, target: Dictionary) -> Array:
	var placed := EditorModel.snap_group(EditorModel.single_group(id), Quaternion.IDENTITY, target)
	return m.add_parts(m.with_mirror(placed))


func test_first_part_and_snap_behind_cockpit() -> void:
	var m := _model()
	var u := m.add_parts(EditorModel.place_free(EditorModel.single_group("ck_open"), Quaternion.IDENTITY, Vector3.ZERO))
	check_eq(u.size(), 1, "Cockpit gesetzt")
	var ck := m.design.find(u[0])
	# rear attach of the cockpit is at z = +0.9, normal +z
	var rear := {}
	for a in PartGeo.world_attach(ck):
		if (a[1] as Vector3).z > 0.9:
			rear = {"pos": a[0], "normal": a[1]}
	var placed := EditorModel.snap_group(EditorModel.single_group("fus_wood"), Quaternion.IDENTITY, rear)
	check_eq(placed.size(), 1, "Rumpf schnappt an")
	check_near(float(placed[0].pos[2]), 0.9 + 1.0, "Rumpf sitzt hinter dem Cockpit")
	check_eq(m.check_place(placed), "", "Platz ist frei")


func test_mirror_wing_gets_partner() -> void:
	var m := _model()
	m.add_parts(EditorModel.place_free(EditorModel.single_group("fus_wood"), Quaternion.IDENTITY, Vector3.ZERO))
	var side := {"pos": Vector3(0.5, 0, 0), "normal": Vector3(1, 0, 0)}
	var u := _place(m, "w_hl_m", side)
	check_eq(u.size(), 2, "Flügel plus Spiegelflügel")
	var a := m.design.find(u[0])
	var b := m.design.find(u[1])
	check_near(float(a.pos[0]), -float(b.pos[0]), "symmetrisch")
	check(a.mir != b.mir, "Spiegelflag gesetzt")
	check_eq(m.partner_of(a).get("uid", -1), b.uid, "Partner wird gefunden")
	var s := AircraftStats.compute(m.design)
	check_near(s.col.x, 0.0, "Auftriebsmittelpunkt in der Mitte", 0.01)


func test_left_side_snap_uses_mirrored_wing() -> void:
	var m := _model()
	m.mirror = false
	var side := {"pos": Vector3(-0.5, 0, 0), "normal": Vector3(-1, 0, 0)}
	var placed := EditorModel.snap_group(EditorModel.single_group("w_hl_m"), Quaternion.IDENTITY, side)
	check(placed[0].mir, "linker Flügel ist gespiegelt statt umgedreht")
	var s := PartGeo.surfaces(placed[0])
	check((s[0].fwd as Vector3).z < -0.9, "Vorderkante zeigt nach vorn")


func test_overlap_is_refused() -> void:
	var m := _model()
	m.add_parts(EditorModel.place_free(EditorModel.single_group("fus_wood"), Quaternion.IDENTITY, Vector3.ZERO))
	var again := EditorModel.place_free(EditorModel.single_group("tank_s"), Quaternion.IDENTITY, Vector3(0, 0, 0.3))
	check(m.check_place(again) != "", "Überschneidung erkannt")
	check_eq(m.add_parts(again).size(), 0, "nicht gesetzt")


func test_money_and_undo_redo() -> void:
	var m := _model()
	var start := GameState.money
	var u := m.add_parts(EditorModel.place_free(EditorModel.single_group("ck_open"), Quaternion.IDENTITY, Vector3.ZERO))
	var price := PartGeo.price(m.design.find(u[0]))
	check_eq(GameState.money, start - price, "Einbau kostet")
	check(m.undo(), "rückgängig")
	check_eq(m.design.count(), 0, "Teil wieder weg")
	check_eq(GameState.money, start, "volle Rückerstattung")
	check(m.redo(), "wiederholen")
	check_eq(m.design.count(), 1, "Teil wieder da")
	check_eq(GameState.money, start - price, "wieder bezahlt")


func test_not_enough_money() -> void:
	var m := _model()
	GameState.money = 10
	var u := m.add_parts(EditorModel.place_free(EditorModel.single_group("eng_jet"), Quaternion.IDENTITY, Vector3.ZERO))
	check_eq(u.size(), 0, "zu teuer")
	check_eq(GameState.money, 10, "Geld unverändert")


func test_move_rotate_delete_with_mirror() -> void:
	var m := _model()
	m.add_parts(EditorModel.place_free(EditorModel.single_group("fus_wood"), Quaternion.IDENTITY, Vector3.ZERO))
	var u := _place(m, "w_hl_m", {"pos": Vector3(0.5, 0, 0), "normal": Vector3(1, 0, 0)})
	m.select(u[0])
	check(m.move_selection(Vector3(0.2, 0, 0.3)), "verschieben")
	var a := m.design.find(u[0])
	var b := m.design.find(u[1])
	check_near(float(a.pos[2]), 0.3, "nach hinten")
	check_near(float(b.pos[2]), 0.3, "Partner auch nach hinten")
	check_near(float(b.pos[0]), -float(a.pos[0]), "Partner gespiegelt")
	check(m.rotate_selection(Vector3(0, 0, 1)), "drehen")
	check(m.partner_of(m.design.find(u[0])).get("uid", -1) == u[1], "nach Drehung noch Partner")
	check(m.delete_selection(), "löschen")
	check_eq(m.design.count(), 1, "beide Flügel gelöscht")


func test_segment_params_change_stats() -> void:
	var m := _model()
	var u := m.add_parts(EditorModel.place_free(EditorModel.single_group("fus_cargo"), Quaternion.IDENTITY, Vector3.ZERO))
	var vol0: float = AircraftStats.compute(m.design).cargo_vol
	m.select(u[0])
	check(m.set_param("len", 2.0), "strecken")
	var vol1: float = AircraftStats.compute(m.design).cargo_vol
	check(vol1 > vol0 * 1.8, "doppelte Länge ≈ doppeltes Volumen (%s → %s)" % [vol0, vol1])
	check(m.set_param("taper", 0.5), "verjüngen")
	check(AircraftStats.compute(m.design).cargo_vol < vol1, "verjüngt = weniger Volumen")


func test_paint_and_copy() -> void:
	var m := _model()
	var u := m.add_parts(EditorModel.place_free(EditorModel.single_group("fus_wood"), Quaternion.IDENTITY, Vector3.ZERO))
	m.paint(u, "8fd3c8")
	check_eq(m.design.find(u[0]).color, "8fd3c8", "gefärbt")
	m.select(u[0])
	check_eq(m.copy_selection(), 1, "kopiert")
	var placed := EditorModel.place_free(m.clipboard, Quaternion.IDENTITY, Vector3(0, 0, 2.0))
	check_eq(m.add_parts(placed).size(), 1, "eingefügt")
	check_eq(m.design.parts[1].color, "8fd3c8", "Farbe mitkopiert")


func test_starter_rebuilt_in_editor_matches_preset_stats() -> void:
	fresh_game()
	var preset := AircraftDesign.from_dict(DB.presets.starter.design)
	var m := EditorModel.new(AircraftDesign.new())
	m.free_build = true
	check(m.load_design(preset), "Bauplan geladen")
	var s := m.stats()
	check(not s.warnings.has("Nicht alle Teile sind verbunden"), "Starter ist zusammenhängend: %s" % [s.warnings])
	check(s.warnings.is_empty(), "Starter ohne Warnungen: %s" % [s.warnings])
