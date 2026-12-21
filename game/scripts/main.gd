extends Node
## App controller: main menu, flights, hangar, and the overlays between them
## (pause, crash, research …). Owns the one persistent World.

const Flight := preload("res://scripts/flight/flight.gd")
const Hangar := preload("res://scripts/editor/hangar.gd")
const EditorUI := preload("res://scripts/editor/editor_ui.gd")
const ResearchUI := preload("res://scripts/ui/research_ui.gd")
const Toasts := preload("res://scripts/ui/toasts.gd")
const StationUI := preload("res://scripts/ui/station_ui.gd")
const TutorialCard := preload("res://scripts/ui/tutorial_card.gd")
const SettingsUI := preload("res://scripts/ui/settings_ui.gd")
const LexiconUI := preload("res://scripts/ui/lexicon_ui.gd")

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
var pilot_name := "Pilot"
var _challenge_plane := {}         # {name, design} of the plane chosen for challenges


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
	var tc := TutorialCard.new()
	tc.main = self
	tc.process_mode = Node.PROCESS_MODE_ALWAYS
	tl.add_child(tc)
	EventBus.toast.connect(func(_t, k): if k == "bad": Sfx.play("warn"))
	EventBus.landed.connect(_on_landed)
	EventBus.story_event.connect(_on_story_event)
	EventBus.mission_failed.connect(func(m, why):
		if why != "abgebrochen":
			EventBus.toast.emit(tr("Auftrag gescheitert: %s – %s") % [tr(m.name), tr(why)], "bad"))
	show_menu()


func _process(delta: float) -> void:
	if not MapUI.baked():
		MapUI.bake_step(world.terrain, 3.0)
	if overlay == null and state in ["flight", "hangar"] and Story.has_queue():
		show_dialog(Story.pop_queue())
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
	v.add_child(UI.button(tr("Herausforderungen"), show_challenges, 20))
	v.add_child(UI.button(tr("Kreativmodus"), func(): start_new("creative"), 20))
	var row := UI.hbox(8)
	var b1 := UI.button(tr("Einstellungen"), show_settings.bind(show_menu), 17)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b1)
	var b2 := UI.button(tr("Lexikon"), show_lexicon.bind(show_menu), 17)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b2)
	v.add_child(row)
	v.add_child(UI.button(tr("Spielstand importieren"), _import_save, 17))


func _confirm_new() -> void:
	if not SaveSystem.has_save():
		_ask_tutorial()
		return
	var v := _overlay(480, tr("Neues Spiel?"))
	v.add_child(UI.label(tr("Der bisherige Spielstand wird überschrieben. Tipp: Du kannst ihn vorher im Pausemenü exportieren."), 16, Pal.INK, true))
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Ja, neu beginnen"), _ask_tutorial, 17), Pal.CORAL))
	h.add_child(UI.button(tr("Zurück"), show_menu, 17))
	v.add_child(h)


func _ask_tutorial() -> void:
	var v := _overlay(500, tr("Mit Tutorial spielen?"))
	v.add_child(UI.label(tr("Das Tutorial zeigt in vier kurzen Schritten, wie du ein Flugzeug baust, fliegst, Fracht lieferst und forschst. Du startest dann im Hangar mit einem leeren Bauplatz."), 16, Pal.INK, true))
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Ja, mit Tutorial"), func(): start_new("campaign", true), 17), Pal.MOSS))
	h.add_child(UI.button(tr("Nein, direkt losfliegen"), func(): start_new("campaign", false), 17))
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


func start_new(mode: String, tutorial := false) -> void:
	GameState.new_game(mode)
	waypoint = Vector3.INF
	if mode == "campaign" and tutorial:
		# build the first plane yourself: the starter's value is paid out instead
		GameState.add_money(GameState.design.total_price())
		GameState.design = AircraftDesign.new()
		GameState.tutorial.done = false
		SaveSystem.save_game()
		go_hangar()
		return
	GameState.tutorial.done = true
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
	if GameState.mode == "challenge" and not test:
		v.add_child(UI.button(tr("Neu starten"), func(): start_challenge(GameState.challenge), 18))
		v.add_child(UI.button(tr("Andere Herausforderung"), show_challenges, 18))
		v.add_child(UI.button(tr("Hauptmenü"), show_menu, 18))
		return
	if Story.active() and not test:
		v.add_child(StationUI.story_box(""))
	if GameState.is_creative() and not test:
		v.add_child(UI.accent(UI.button(tr("Kreativ-Einstellungen"), show_creative, 18), Pal.TURQUOISE))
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
			EventBus.toast.emit(tr("Gespeichert als %s") % tr(f), "good"), 16))
	var row := UI.hbox(8)
	var b1 := UI.button(tr("Einstellungen"), show_settings.bind(show_pause), 16)
	b1.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b1)
	var b2 := UI.button(tr("Lexikon"), show_lexicon.bind(show_pause), 16)
	b2.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	row.add_child(b2)
	v.add_child(row)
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
	if GameState.mode == "challenge" and not test:
		v.add_child(UI.label(tr("Herausforderung gescheitert – aber Übung macht den Meisterflieger."), 15, Pal.SLATE, true))
		v.add_child(UI.accent(UI.button(tr("Nochmal"), func(): start_challenge(GameState.challenge), 18), Pal.MOSS))
		v.add_child(UI.button(tr("Andere Herausforderung"), show_challenges, 18))
		v.add_child(UI.button(tr("Hauptmenü"), show_menu, 18))
		return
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
	editor_ui.open_lexicon.connect(func(): show_lexicon(Callable()))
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


## Developer helper (screenshot tool / bug reports): load a blueprint code as the current plane.
func dev_code(code: String) -> void:
	var d := AircraftDesign.from_code(code)
	if d:
		GameState.design = d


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


## Developer helper (screenshot tool): print render/performance numbers to the console.
func dev_perf(_x: String = "") -> void:
	print("PERF fps=%d draw_calls=%d primitives=%d objects=%d nodes=%d mem_static=%.0fMB video=%.0fMB" % [
		Performance.get_monitor(Performance.TIME_FPS),
		Performance.get_monitor(Performance.RENDER_TOTAL_DRAW_CALLS_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_PRIMITIVES_IN_FRAME),
		Performance.get_monitor(Performance.RENDER_TOTAL_OBJECTS_IN_FRAME),
		Performance.get_monitor(Performance.OBJECT_NODE_COUNT),
		Performance.get_monitor(Performance.MEMORY_STATIC) / 1048576.0,
		Performance.get_monitor(Performance.RENDER_VIDEO_MEM_USED) / 1048576.0])


## Developer helper (screenshot tool): simulated finger tap, e.g. dev_tap:580;450.
func dev_tap(arg: String) -> void:
	var xy := arg.split(";")
	var pos := Vector2(float(xy[0]), float(xy[1]))
	for pressed in [true, false]:
		var e := InputEventScreenTouch.new()
		e.index = 0
		e.position = pos
		e.pressed = pressed
		Input.parse_input_event(e)
		await get_tree().process_frame
		pass


## Developer helper (screenshot tool): switch language without saving, e.g. dev_lang:en.
func dev_lang(code: String) -> void:
	TranslationServer.set_locale(code)
	show_menu()


## Developer helper (screenshot tool): set the clock, e.g. dev_time:22 for night.
func dev_time(h: String) -> void:
	GameState.time_of_day = float(h)
	if flight and flight.aircraft:
		flight.aircraft.lights_on = flight.aircraft.has_util("light") and (float(h) > 19.0 or float(h) < 6.0)


# ============================================================ story dialogue
func show_dialog(lines: Array) -> void:
	if lines.is_empty():
		return
	_close_overlay()
	var d := DialogUI.new()
	d.setup(lines)
	d.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer.add_child(d)
	overlay = d
	overlay_kind = "dialog"
	get_tree().paused = true
	d.finished.connect(func():
		if overlay == d:
			_close_overlay())


func _on_story_event(id: String) -> void:
	if id.begins_with("challenge_done:"):
		_challenge_result(float(id.get_slice(":", 1)))
	elif id.begins_with("chapter:") or id == "finished":
		SaveSystem.save_game()


# ============================================================ challenges
static func fmt_time(t: float) -> String:
	return "%d:%05.2f" % [int(t) / 60, fmod(t, 60.0)]


func show_challenges() -> void:
	_end_flight()
	_end_hangar()
	state = "menu"
	menu_cam.make_current()
	var v := _overlay(680, tr("Herausforderungen"))
	v.add_child(UI.label(tr("Zeitrennen mit lokaler Bestenliste. Die Uhr läuft bis das Flugzeug am Ziel steht."), 15, Pal.SLATE, true))
	var list := UI.vbox(8)
	v.add_child(UI.scroll(list, 400))
	for ch in DB.challenges:
		var p := UI.panel(Color(Pal.SAND_LIGHT, 0.9))
		var cv := UI.vbox(2)
		p.add_child(cv)
		var h := UI.hbox(8)
		cv.add_child(h)
		var t := UI.label(tr(ch.name), 18)
		t.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		h.add_child(t)
		var best := Leaderboard.best(ch.id)
		var medal := Leaderboard.medal(ch, best) if best != INF else 0
		var btxt := (tr("Bestzeit %s") % fmt_time(best) + ("  " + "★".repeat(medal) if medal > 0 else "")) if best != INF else tr("noch keine Zeit")
		h.add_child(UI.label(btxt, 14, Pal.MOSS_DARK))
		cv.add_child(UI.label(tr(ch.desc), 14, Pal.INK, true))
		var md: Array = ch.medals
		cv.add_child(UI.label(tr("Gold ≤ %s · Silber ≤ %s · Bronze ≤ %s") % [fmt_time(md[0]), fmt_time(md[1]), fmt_time(md[2])], 13, Pal.SLATE))
		if ch.has("hint"):
			cv.add_child(UI.label(tr(ch.hint), 13, Pal.CORAL_DARK, true))
		var row := UI.hbox(6)
		cv.add_child(row)
		row.add_child(UI.spacer())
		row.add_child(UI.button(tr("Bestenliste"), _show_board.bind(ch), 14))
		row.add_child(UI.accent(UI.button(tr("Fliegen"), _pick_plane.bind(ch), 15), Pal.MOSS))
		list.add_child(p)
	v.add_child(UI.button(tr("Zurück"), show_menu, 17))


func _show_board(ch: Dictionary, highlight := -1) -> void:
	var v := _overlay(520, tr("Bestenliste: %s") % tr(ch.name))
	var e := Leaderboard.entries(ch.id)
	if e.is_empty():
		v.add_child(UI.label(tr("Noch keine Zeiten – sei die oder der Erste!"), 15, Pal.SLATE))
	for i in e.size():
		var r: Dictionary = e[i]
		var m := Leaderboard.medal(ch, float(r.time))
		var line := "%d.  %s   %s   %s  (%s)" % [i + 1, fmt_time(float(r.time)), "★".repeat(m), r.name, tr(r.get("plane", ""))]
		v.add_child(UI.label(line, 16, Pal.CORAL_DARK if i == highlight else Pal.INK))
	var h := UI.hbox(8)
	h.add_child(UI.accent(UI.button(tr("Fliegen"), _pick_plane.bind(ch), 16), Pal.MOSS))
	h.add_child(UI.button(tr("Zurück"), show_challenges, 16))
	v.add_child(h)


## Planes for challenges: presets plus the blueprints of the campaign save.
func challenge_planes() -> Array:
	var out: Array = []
	for id in DB.presets:
		out.append({"name": DB.presets[id].name, "design": DB.presets[id].design, "id": id})
	if FileAccess.file_exists(SaveSystem.PATH):
		var d = JSON.parse_string(FileAccess.get_file_as_string(SaveSystem.PATH))
		if typeof(d) == TYPE_DICTIONARY:
			for bp in d.get("blueprints", []):
				if typeof(bp) == TYPE_DICTIONARY and bp.has("design"):
					out.append({"name": str(bp.get("name", "?")), "design": bp.design, "id": ""})
	return out


func _pick_plane(ch: Dictionary) -> void:
	var v := _overlay(560, tr("Flugzeug für „%s“") % tr(ch.name))
	if ch.has("hint"):
		v.add_child(UI.label(tr(ch.hint), 14, Pal.CORAL_DARK, true))
	var list := UI.vbox(6)
	v.add_child(UI.scroll(list, 320))
	for pl in challenge_planes():
		var d := AircraftDesign.from_dict(pl.design)
		var st := AircraftStats.compute(d)
		var p := UI.panel(Color(Pal.SAND_LIGHT, 0.9))
		var row := UI.hbox(8)
		p.add_child(row)
		var info := UI.vbox(0)
		info.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(info)
		info.add_child(UI.label(tr(pl.name) + ("  ★" if pl.id != "" and pl.id == ch.get("plane", "") else ""), 16))
		var line := tr("%d Teile · max. %d km/h · Reichweite %.1f km") % [int(st.parts), roundi(float(st.v_max) * 3.6), st.range_km]
		if ch.has("cargo"):
			var hold: Array = []
			var got := CargoLogic.auto_load(d, hold, ch.cargo, int(ch.units), -1)
			line += " · " + tr("Fracht %d/%d") % [got, int(ch.units)]
		info.add_child(UI.label(line, 13, Pal.SLATE))
		var go := UI.accent(UI.button(tr("Los"), func():
			_challenge_plane = pl
			start_challenge(ch), 15), Pal.MOSS)
		row.add_child(go)
		list.add_child(p)
	v.add_child(UI.button(tr("Zurück"), show_challenges, 16))


func start_challenge(ch: Dictionary) -> void:
	if _challenge_plane.is_empty():
		_challenge_plane = {"name": DB.presets.starter.name, "design": DB.presets.starter.design, "id": "starter"}
	GameState.new_game("challenge")
	GameState.challenge = ch
	GameState.design = AircraftDesign.from_dict(_challenge_plane.design)
	GameState.refuel_free()
	if ch.has("cargo"):
		CargoLogic.auto_load(GameState.design, GameState.cargo_hold, ch.cargo, int(ch.units), -1)
	var from: String = ch.get("from", ch.to)
	GameState.current_airport = from
	waypoint = Vector3.INF
	go_flight(from, {"challenge": ch})


func _challenge_result(raw: float) -> void:
	var ch: Dictionary = GameState.challenge
	if ch.is_empty():
		return
	var damaged := 0
	for it in GameState.cargo_hold:
		if it.get("damaged", false):
			damaged += 1
	var t := raw + damaged * 5.0
	var medal := Leaderboard.medal(ch, t)
	Sfx.play("jingle")
	var v := _overlay(500, tr("Geschafft: %s") % tr(ch.name))
	get_tree().paused = true
	var big := UI.label(fmt_time(t), 40, Pal.INK)
	big.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(big)
	var ml := UI.label(("★".repeat(medal) + "  " + tr(Leaderboard.medal_name(medal))) if medal > 0 else tr("Keine Medaille – versuch's nochmal!"), 22, Pal.WARN if medal > 0 else Pal.SLATE)
	ml.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	v.add_child(ml)
	if damaged > 0:
		v.add_child(UI.label(tr("+%d s Strafzeit für beschädigte Fracht") % (damaged * 5), 14, Pal.CORAL_DARK))
	var old_best := Leaderboard.best(ch.id)
	if t < old_best:
		v.add_child(UI.label(tr("Neue Bestzeit!"), 18, Pal.MOSS_DARK))
	var h := UI.hbox(8)
	v.add_child(h)
	var name_edit := LineEdit.new()
	name_edit.text = pilot_name
	name_edit.max_length = 16
	name_edit.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	h.add_child(name_edit)
	var plane: String = _challenge_plane.get("name", "")
	var save_btn := UI.accent(UI.button(tr("In Bestenliste eintragen"), func(): pass, 15), Pal.MOSS)
	h.add_child(save_btn)
	save_btn.pressed.connect(func():
		pilot_name = name_edit.text.strip_edges() if name_edit.text.strip_edges() != "" else "Pilot"
		var place := Leaderboard.submit(ch.id, pilot_name, t, plane)
		_show_board(ch, place - 1))
	var row := UI.hbox(8)
	v.add_child(row)
	row.add_child(UI.button(tr("Nochmal"), func(): start_challenge(ch), 16))
	row.add_child(UI.button(tr("Andere Herausforderung"), show_challenges, 16))
	row.add_child(UI.button(tr("Hauptmenü"), show_menu, 16))


# ============================================================ creative mode
func show_creative() -> void:
	var v := _overlay(520, tr("Kreativ-Einstellungen"))
	overlay_kind = "pause"
	get_tree().paused = true
	# time of day
	v.add_child(UI.label(tr("Uhrzeit"), 17))
	var th := UI.hbox(8)
	v.add_child(th)
	var slider := HSlider.new()
	slider.min_value = 0.0
	slider.max_value = 24.0
	slider.step = 0.25
	slider.value = GameState.creative_time if GameState.creative_time >= 0.0 else GameState.time_of_day
	slider.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	slider.custom_minimum_size.y = 32
	th.add_child(slider)
	var tl := UI.label("", 16)
	tl.custom_minimum_size.x = 64
	th.add_child(tl)
	var run := CheckBox.new()
	run.text = tr("Zeit läuft weiter")
	run.button_pressed = GameState.creative_time < 0.0
	v.add_child(run)
	var upd := func():
		tl.text = "%02d:%02d" % [int(slider.value) % 24, int(fmod(slider.value, 1.0) * 60.0)]
		if run.button_pressed:
			GameState.creative_time = -1.0
			GameState.time_of_day = fmod(slider.value, 24.0)
		else:
			GameState.creative_time = slider.value
		world.update_daylight()
	slider.value_changed.connect(func(_x): upd.call())
	run.toggled.connect(func(_x): upd.call())
	upd.call()
	# weather
	v.add_child(UI.label(tr("Wetter"), 17))
	var wo := OptionButton.new()
	var kinds := ["auto", "clear", "rain", "fog", "wind"]
	var names := ["Wie es kommt", "Klar", "Regen", "Nebel", "Gegenwind"]   # i18n
	for i in kinds.size():
		wo.add_item(tr(names[i]), i)
	wo.selected = maxi(kinds.find(GameState.creative_weather if GameState.creative_weather != "" else "auto"), 0)
	wo.item_selected.connect(func(i):
		GameState.creative_weather = kinds[i]
		world.generate_weather())
	v.add_child(wo)
	# free spawn
	v.add_child(UI.label(tr("Freier Start"), 17))
	var sh := UI.hbox(8)
	v.add_child(sh)
	var ao := OptionButton.new()
	ao.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var ids := DB.airport_ids()
	for i in ids.size():
		ao.add_item(tr(DB.airport(ids[i]).name), i)
	ao.selected = maxi(ids.find(GameState.current_airport), 0)
	sh.add_child(ao)
	sh.add_child(UI.button(tr("Dort starten"), func():
		GameState.current_airport = ids[ao.selected]
		go_flight(GameState.current_airport), 15))
	var air := UI.button(tr("In der Luft am Wegpunkt starten"), func():
		var wp := waypoint
		go_flight(GameState.current_airport, {"air": {"spawn": [wp.x, maxf(world.height_at(wp.x, wp.z), 0.0) + 250.0, wp.z], "to": GameState.current_airport, "speed": 45.0}}), 15)
	air.disabled = waypoint == Vector3.INF
	air.tooltip_text = tr("Setze zuerst auf der Karte (M) einen Wegpunkt.")
	v.add_child(air)
	if waypoint == Vector3.INF:
		v.add_child(UI.label(tr("Tipp: Auf der Karte (M) einen Wegpunkt setzen, dann dort in der Luft starten."), 13, Pal.SLATE, true))
	var hh := UI.hbox(8)
	v.add_child(hh)
	hh.add_child(UI.button(tr("Hangar öffnen"), go_hangar, 16))
	hh.add_child(UI.accent(UI.button(tr("Zurück"), show_pause, 16), Pal.MOSS))


## Developer helper (screenshot tool): advance the open story dialogue by one line.
func dev_dialog_next() -> void:
	if overlay is DialogUI:
		(overlay as DialogUI)._advance()
		(overlay as DialogUI)._advance()


## Developer helper (screenshot tool): start a challenge by id, or fake its finish time.
func dev_challenge(id: String) -> void:
	for ch in DB.challenges:
		if ch.id == id:
			_challenge_plane = {}
			start_challenge(ch)


func dev_challenge_done(t: String) -> void:
	EventBus.story_event.emit("challenge_done:" + t)


## Developer helper (screenshot tool): new campaign with tutorial.
func dev_tutorial() -> void:
	start_new("campaign", true)


# ============================================================ settings & lexicon
func _full_overlay(c: Control, kind: String, back: Callable) -> void:
	_close_overlay()
	c.process_mode = Node.PROCESS_MODE_ALWAYS
	ui_layer.add_child(c)
	overlay = c
	overlay_kind = kind
	get_tree().paused = state != "menu"
	c.closed.connect(func():
		_close_overlay()
		if back.is_valid():
			back.call())


func show_settings(back: Callable = Callable()) -> void:
	_full_overlay(SettingsUI.new(), "settings", back)


func show_lexicon(back: Callable = Callable()) -> void:
	_full_overlay(LexiconUI.new(), "lexicon", back)
