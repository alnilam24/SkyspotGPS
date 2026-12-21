extends Node
## App controller: main menu, flights, hangar, and the overlays between them
## (pause, crash, research …). Owns the one persistent World.

const Flight := preload("res://scripts/flight/flight.gd")
const Hangar := preload("res://scripts/editor/hangar.gd")
const EditorUI := preload("res://scripts/editor/editor_ui.gd")
const ResearchUI := preload("res://scripts/ui/research_ui.gd")
const Toasts := preload("res://scripts/ui/toasts.gd")
const StationUI := preload("res://scripts/ui/station_ui.gd")

var world: World
var flight: Node3D
var hangar: Node3D
var editor_ui: Control
var editor_model: EditorModel
var ui_layer: CanvasLayer          # menus and overlays
var overlay: Control               # the one open overlay (pause, crash, …) or null
var menu_cam: Camera3D
var state := "menu"                # menu / flight / hangar
var overlay_kind := ""
var _menu_angle := 0.0
var _autosave_timer := 0.0
var waypoint := Vector3.INF        # survives station visits and respawns


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	world = World.new()
	world.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(world)
	menu_cam = Camera3D.new()
	menu_cam.far = 9000.0
	add_child(menu_cam)
	ui_layer = CanvasLayer.new()
	ui_layer.layer = 10
	add_child(ui_layer)
	var tl := CanvasLayer.new()
	tl.layer = 20
	add_child(tl)
	tl.add_child(Toasts.new())
	EventBus.toast.connect(func(_t, k): if k == "bad": Sfx.play("warn"))
	EventBus.landed.connect(_on_landed)
	EventBus.mission_failed.connect(func(m, why):
		if why != "abgebrochen":
			EventBus.toast.emit(tr("Auftrag gescheitert: %s – %s") % [tr(m.name), tr(why)], "bad"))
	show_menu()


func _process(delta: float) -> void:
	if not MapUI.baked():
		MapUI.bake_step(world.terrain, 3.0)
	if state == "menu":
		_menu_angle += delta * 0.04
		var c := Vector3(0, 0, 120)
		menu_cam.position = c + Vector3(cos(_menu_angle) * 900.0, 260.0, sin(_menu_angle) * 900.0)
		menu_cam.look_at(c + Vector3(0, 40, 0), Vector3.UP)
		world.ensure_around(menu_cam.position, 900.0)
	elif state == "hangar":
		_autosave_timer += delta
		if _autosave_timer > 60.0:
			_autosave_timer = 0.0
			SaveSystem.save_game()


# ============================================================ helpers
func _unhandled_input(event: InputEvent) -> void:
	if overlay and overlay_kind == "pause" and event.is_action_pressed("pause"):
		_close_overlay()
		get_viewport().set_input_as_handled()


func _close_overlay() -> void:
	overlay_kind = ""
	if overlay:
		overlay.queue_free()
		overlay = null
	get_tree().paused = false


func _overlay(width: int, title: String) -> VBoxContainer:
	_close_overlay()
	var r := UI.modal(ui_layer, width, title)
	overlay = r[0]
	overlay.process_mode = Node.PROCESS_MODE_ALWAYS
	return r[1]


func _end_flight() -> void:
	if flight:
		flight.cleanup()
		flight.queue_free()
		flight = null


func _end_hangar() -> void:
	if hangar:
		hangar.queue_free()
		hangar = null
	if editor_ui:
		editor_ui.queue_free()
		editor_ui = null
	world.visible = true


# ============================================================ main menu
func show_menu() -> void:
	_close_overlay()
	_end_flight()
	_end_hangar()
	state = "menu"
	menu_cam.make_current()
	var v := _overlay(420, "")
	overlay.get_child(0).color = Color(0, 0, 0, 0.0)
	var t := UI.label("Wolkenwerkstatt", 40, Pal.INK)
	t.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(t)
	var st := UI.label(tr("Flugzeuge bauen · Fracht fliegen · Inseln versorgen"), 16, Pal.SLATE)
	st.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(st)
	v.add_child(UI.spacer(false))
	if SaveSystem.has_save():
		v.add_child(UI.accent(UI.button(tr("Weiter"), _continue, 20), Pal.MOSS))
	v.add_child(UI.button(tr("Neues Spiel"), _confirm_new, 20))
	v.add_child(UI.button(tr("Kreativmodus"), func(): start_new("creative"), 20))
	v.add_child(UI.button(tr("Spielstand importieren"), _import_save, 17))


func _confirm_new() -> void:
	if not SaveSystem.has_save():
		start_new("campaign")
		return
	var v := _overlay(480, tr("Neues Spiel?"))
	v.add_child(UI.label(tr("Der bisherige Spielstand wird überschrieben. Tipp: Du kannst ihn vorher im Pausemenü exportieren."), 16, Pal.INK, true))
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Ja, neu beginnen"), func(): start_new("campaign"), 17), Pal.CORAL))
	h.add_child(UI.button(tr("Zurück"), show_menu, 17))
	v.add_child(h)


func _import_save() -> void:
	SaveSystem.import_file()
	if not SaveSystem.imported.is_connected(_on_imported):
		SaveSystem.imported.connect(_on_imported)


func _on_imported(ok: bool) -> void:
	if ok:
		EventBus.toast.emit(tr("Spielstand importiert"), "good")
		SaveSystem.save_game()
		show_menu()
	else:
		EventBus.toast.emit(tr("Datei konnte nicht gelesen werden"), "bad")


func start_new(mode: String) -> void:
	GameState.new_game(mode)
	SaveSystem.save_game()
	go_flight(GameState.current_airport)


func _continue() -> void:
	if SaveSystem.load_game():
		go_flight(GameState.current_airport)
	else:
		EventBus.toast.emit(tr("Spielstand konnte nicht geladen werden"), "bad")


# ============================================================ flight
func go_flight(airport_id: String, opts := {}) -> void:
	_close_overlay()
	_end_flight()
	_end_hangar()
	state = "flight"
	world.generate_weather()
	flight = Flight.new()
	flight.process_mode = Node.PROCESS_MODE_PAUSABLE
	add_child(flight)
	flight.start(world, airport_id, opts)
	flight.open_pause.connect(show_pause)
	flight.crashed.connect(_on_crash)
	flight.open_station.connect(_on_station)
	flight.open_map.connect(func(): show_map())
	flight.waypoint = waypoint
	flight.refresh()
	flight.waypoint_reached.connect(func(): waypoint = Vector3.INF)


func show_pause() -> void:
	if flight == null:
		return
	var test: bool = flight.test_flight
	var v := _overlay(420, tr("Pause"))
	overlay_kind = "pause"
	get_tree().paused = true
	v.add_child(UI.accent(UI.button(tr("Weiter"), _close_overlay, 18), Pal.MOSS))
	if test:
		v.add_child(UI.button(tr("Zurück zum Hangar"), go_hangar, 18))
		v.add_child(UI.button(tr("Testflug neu starten"), func(): go_flight(GameState.current_airport, {"test_flight": true}), 18))
	else:
		var a: Aircraft = flight.aircraft
		var ap := world.airport_at(a.global_position)
		if a.on_ground and a.ground_speed < 2.5 and not ap.is_empty() and ap.get("hangar", false):
			v.add_child(UI.button(tr("In den Hangar"), go_hangar, 18))
		v.add_child(UI.button(tr("Zum letzten Flugplatz zurück"), _confirm_return, 18))
		v.add_child(UI.button(tr("Spielstand exportieren"), func():
			SaveSystem.save_game()
			var f := SaveSystem.export_file()
			EventBus.toast.emit(tr("Gespeichert als %s") % f, "good"), 16))
	v.add_child(UI.button(tr("Hauptmenü"), func():
		SaveSystem.save_game()
		show_menu(), 18))


func _confirm_return() -> void:
	var cost := mini(Economy.salvage_cost(GameState.design) / 2, GameState.money)
	var v := _overlay(460, tr("Zurückschleppen?"))
	v.add_child(UI.label(tr("Ein Schlepper bringt dein Flugzeug zurück nach %s. Kosten: %s. Fracht bleibt an Bord.") % [tr(DB.airport(GameState.current_airport).name), Economy.format_money(cost)], 16, Pal.INK, true))
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Zurückschleppen"), func():
		GameState.add_money(-cost)
		go_flight(GameState.current_airport), 17), Pal.CORAL))
	h.add_child(UI.button(tr("Abbrechen"), show_pause, 17))
	v.add_child(h)


func _on_crash(reason: String) -> void:
	await get_tree().create_timer(2.2).timeout
	if flight == null:
		return
	var test: bool = flight.test_flight
	var v := _overlay(480, tr("Bruchlandung"))
	get_tree().paused = true
	v.add_child(UI.label(reason, 18, Pal.BAD, true))
	if test:
		v.add_child(UI.label(tr("Beim Testflug kostet das nichts. Schau dir die Hinweise im Statistik-Panel an."), 15, Pal.SLATE, true))
		v.add_child(UI.accent(UI.button(tr("Zurück zum Hangar"), go_hangar, 18), Pal.MOSS))
		v.add_child(UI.button(tr("Nochmal versuchen"), func(): go_flight(GameState.current_airport, {"test_flight": true}), 18))
		return
	var cost := mini(Economy.salvage_cost(GameState.design), GameState.money)
	v.add_child(UI.label(tr("Das Flugzeug wird geborgen und repariert. Geladene Fracht ist verloren."), 15, Pal.INK, true))
	v.add_child(UI.accent(UI.button(tr("Bergen und reparieren (%s)") % Economy.format_money(cost), func():
		GameState.add_money(-cost)
		_salvage(reason), 18), Pal.CORAL))


func _salvage(reason: String) -> void:
	GameState.lost_parts.clear()
	for m in GameState.missions_active.duplicate():
		if GameState.cargo_hold.any(func(it): return int(it.mission) == int(m.uid)):
			MissionManager.fail(m, reason)
	GameState.cargo_hold.clear()
	GameState.fuel = maxf(GameState.fuel, GameState.fuel_capacity() * 0.3)
	GameState.clamp_fuel()
	SaveSystem.save_game()
	go_flight(GameState.current_airport)


func _on_station(ap_id: String, tab := "missions") -> void:
	_close_overlay()
	var st := StationUI.new()
	st.setup(ap_id, tab)
	st.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer.add_child(st)
	overlay = st
	overlay_kind = "station"
	get_tree().paused = true
	st.closed.connect(func():
		SaveSystem.save_game()
		go_flight(ap_id))
	st.open_hangar.connect(go_hangar)
	st.open_research.connect(func(): show_research(func(): _on_station(ap_id, "missions")))
	st.open_map.connect(func(): show_map(func(): _on_station(ap_id, "missions")))


## Landing at an airport delivers everything destined for it and shows the rating.
func _on_landed(ap_id: String, sink: float) -> void:
	if flight == null or flight.test_flight:
		return
	var results := MissionManager.deliver_at(ap_id, sink)
	if results.is_empty():
		return
	flight.refresh()
	Sfx.play("jingle")
	var v := _overlay(520, tr("Lieferung in %s") % tr(DB.airport(ap_id).name))
	get_tree().paused = true
	for r in results:
		var m: Dictionary = r.mission
		var p := UI.panel(Color(Pal.SAND_LIGHT, 0.9))
		var b := UI.vbox(2)
		p.add_child(b)
		b.add_child(UI.label("%s: %d × %s" % [tr(m.name), int(r.units), tr(DB.cargo[m.cargo].name)], 17))
		if r.failed:
			b.add_child(UI.label(tr("Gescheitert: ") + tr(r.reason), 16, Pal.BAD, true))
		elif r.done:
			var stars := UI.label(UI.stars(int(r.stars)), 34, Pal.WARN)
			stars.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
			b.add_child(stars)
			b.add_child(UI.label(tr("Auftrag erledigt! +%s · +%d FP") % [Economy.format_money(int(r.money)), int(r.fp)], 16, Pal.MOSS_DARK))
			b.add_child(UI.label(_star_text(m, int(r.stars), sink), 14, Pal.SLATE, true))
		else:
			b.add_child(UI.label(tr("Teillieferung: +%s. Es fehlen noch %d.") % [Economy.format_money(int(r.money)), int(m.units) - int(m.delivered)], 16, Pal.INK, true))
			if r.reason != "":
				b.add_child(UI.label(tr(r.reason), 14, Pal.CORAL_DARK, true))
		v.add_child(p)
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Station öffnen"), func(): _on_station(ap_id), 17), Pal.MOSS))
	h.add_child(UI.button(tr("Weiter"), _close_overlay, 17))
	v.add_child(h)
	SaveSystem.save_game()


func _star_text(m: Dictionary, stars: int, sink: float) -> String:
	var t := tr("1 Stern für die Lieferung")
	if stars >= 2:
		t += ", " + tr("1 für die Zeit")
	t += ". " + tr("Landung mit %.1f m/s Sinkrate") % sink
	if sink >= 2.2:
		t += " – " + tr("unter 2,2 m/s gibt es einen Stern mehr")
	return t + "."


# ============================================================ hangar
func go_hangar() -> void:
	_close_overlay()
	_end_flight()
	_end_hangar()
	state = "hangar"
	world.visible = false
	if not GameState.lost_parts.is_empty() and not GameState.is_creative():
		var c := mini(Economy.repair_cost(), GameState.money)
		GameState.add_money(-c)
		GameState.lost_parts.clear()
		EventBus.toast.emit(tr("Abgebrochene Teile ersetzt (%s)") % Economy.format_money(c), "info")
	editor_model = EditorModel.new(GameState.design)
	editor_model.free_build = GameState.is_creative()
	hangar = Hangar.new()
	add_child(hangar)
	hangar.setup(editor_model)
	editor_ui = EditorUI.new()
	ui_layer.add_child(editor_ui)
	editor_ui.setup(editor_model, hangar)
	editor_ui.done.connect(_leave_hangar)
	editor_ui.test_flight.connect(func():
		GameState.clamp_fuel()
		SaveSystem.save_game()
		go_flight(GameState.current_airport, {"test_flight": true}))
	editor_ui.open_research.connect(show_research)
	EventBus.tutorial_event.emit("hangar_opened")


func _leave_hangar() -> void:
	GameState.clamp_fuel()
	if GameState.is_creative():
		GameState.refuel_free()
	SaveSystem.save_game()
	go_flight(GameState.current_airport)


## Map overlay (pauses the game). on_close re-opens whatever was open before (e.g. the station).
func show_map(on_close: Callable = Callable()) -> void:
	if flight == null:
		return
	_close_overlay()
	var m := MapUI.new()
	var a: Aircraft = flight.aircraft
	var opts := {"waypoint": waypoint, "weather": world.weather_zones}
	if a and not a.is_crashed:
		var info: Dictionary = flight.map_info()
		opts.merge(info)
	m.setup(world.terrain, opts)
	m.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer.add_child(m)
	overlay = m
	overlay_kind = "map"
	get_tree().paused = true
	m.waypoint_changed.connect(func(p: Vector3):
		waypoint = p
		if flight:
			flight.waypoint = p
			flight.refresh())
	m.closed.connect(func():
		_close_overlay()
		if on_close.is_valid():
			on_close.call())


func show_research(on_close: Callable = Callable()) -> void:
	_close_overlay()
	var r := ResearchUI.new()
	r.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer.add_child(r)
	overlay = r
	if state == "flight":
		get_tree().paused = true
	r.closed.connect(func():
		_close_overlay()
		if on_close.is_valid():
			on_close.call()
		elif editor_ui:
			editor_ui.call("_show_cat", editor_ui.get("_cat")))


## Developer helper (screenshot tool): start building a part in the hangar.
func dev_build(id: String) -> void:
	if hangar:
		hangar.set_build(EditorModel.single_group(id, "fff8ec"))


## Developer helper (screenshot tool): accept the first board mission and open loading.
func dev_accept_first() -> void:
	var b := MissionManager.board(GameState.current_airport)
	for m in b:
		if m.cargo != "" and DB.cargo[m.cargo].cat != "passenger":
			MissionManager.accept(m)
			break
	_on_station(GameState.current_airport, "load")


## Developer helper (screenshot tool): put the plane in the air heading for an island.
func dev_fly_to(island_id: String) -> void:
	if flight == null:
		return
	var c: Array = DB.islands[island_id].center
	var r := float(DB.islands[island_id].radius)
	var goal := Vector3(c[0], 0, c[1])
	var start := goal + (Vector3.ZERO - goal).normalized() * r * 1.5 + Vector3(0, 320, 0)
	flight._spawn_air({"spawn": [start.x, start.y, start.z], "to": DB.islands[island_id].airports[0].id, "speed": 45.0})


## Developer helper (screenshot tool): set the clock, e.g. dev_time:22 for night.
func dev_time(h: String) -> void:
	GameState.time_of_day = float(h)
	if flight and flight.aircraft:
		flight.aircraft.lights_on = flight.aircraft.has_util("light") and (float(h) > 19.0 or float(h) < 6.0)
