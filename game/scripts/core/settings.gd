extends Node
## Player settings + input map. Defaults are registered in code so every binding can be remapped.

const PATH := "user://settings.cfg"

var quality := "mid"            # low / mid / high
var view_distance := 6000.0     # metres
var vol_master := 0.8
var vol_engine := 0.8
var vol_fx := 0.8
var mouse_sens := 1.0
var invert_pitch := false
var language := "de"
var units := "kmh"              # kmh / kn
var day_speed := 1.0            # 1.0 = one game day per 24 minutes
var touch_controls := "auto"    # auto / on / off
var show_tips := true

## action -> [display name, default events]. Keys use physical keycodes.
const ACTIONS := {
	"throttle_up": ["Gas geben", [KEY_W, KEY_SHIFT], [JOY_AXIS_TRIGGER_RIGHT]],   # i18n
	"throttle_down": ["Gas wegnehmen", [KEY_S, KEY_CTRL], [JOY_AXIS_TRIGGER_LEFT]],   # i18n
	"pitch_up": ["Nase hoch", [KEY_DOWN], []],   # i18n
	"pitch_down": ["Nase runter", [KEY_UP], []],   # i18n
	"roll_left": ["Rollen links", [KEY_A, KEY_LEFT], []],   # i18n
	"roll_right": ["Rollen rechts", [KEY_D, KEY_RIGHT], []],   # i18n
	"yaw_left": ["Gieren links", [KEY_Q], []],   # i18n
	"yaw_right": ["Gieren rechts", [KEY_E], []],   # i18n
	"gear": ["Fahrwerk ein/aus", [KEY_G], [JOY_BUTTON_Y]],   # i18n
	"brake": ["Radbremse", [KEY_B], [JOY_BUTTON_X]],   # i18n
	"reverse": ["Umkehrschub (halten)", [KEY_R], [JOY_BUTTON_LEFT_SHOULDER]],   # i18n
	"flaps": ["Landeklappen", [KEY_F], []],   # i18n
	"chute": ["Bremsschirm", [KEY_P], []],   # i18n
	"booster": ["Raketen-Booster", [KEY_SPACE], [JOY_BUTTON_RIGHT_SHOULDER]],   # i18n
	"drop": ["Fracht abwerfen", [KEY_H], []],   # i18n
	"lights": ["Scheinwerfer", [KEY_L], []],   # i18n
	"camera": ["Kamera wechseln", [KEY_C], [JOY_BUTTON_BACK]],   # i18n
	"map": ["Karte", [KEY_M], []],   # i18n
	"interact": ["Flugplatz öffnen", [KEY_ENTER, KEY_KP_ENTER], [JOY_BUTTON_A]],   # i18n
	"pause": ["Pause / zurück", [KEY_ESCAPE], [JOY_BUTTON_START]],   # i18n
	"respawn": ["Zurück zum Flugplatz", [KEY_BACKSPACE], []],   # i18n
	"ed_rot_x": ["Teil kippen (X-Achse)", [KEY_Q], []],   # i18n
	"ed_rot_y": ["Teil drehen (Y-Achse)", [KEY_E], []],   # i18n
	"ed_rot_z": ["Teil rollen (Z-Achse)", [KEY_R], []],   # i18n
	"ed_mirror": ["Spiegelmodus", [KEY_X], []],   # i18n
	"ed_delete": ["Teil löschen", [KEY_DELETE], []],   # i18n
	"ed_view_reset": ["Kamera zurücksetzen", [KEY_V], []],   # i18n
	"ed_drag_view": ["Widerstands-Ansicht", [KEY_T], []],   # i18n
	"ed_paint": ["Pinsel-Werkzeug", [KEY_K], []],   # i18n
}

var bindings := {}   # action -> Array of keycodes (user overrides)


## UI font: Nunito SemiBold (rounded, OFL) with the arrows/stars/check marks of the DejaVu subset
## merged into the same file (glyph fallback chains are unreliable in the web build).
func _add_symbol_font() -> void:
	var nunito: FontFile = load("res://fonts/Nunito-SemiBold.ttf")
	if nunito == null or ThemeDB.fallback_font == nunito:
		return
	var old := ThemeDB.fallback_font
	if old:
		var fb: Array[Font] = [old]
		nunito.fallbacks = fb
	ThemeDB.fallback_font = nunito
	# the engine's default theme carries its own font reference – point it at Nunito as well
	var dt := ThemeDB.get_default_theme()
	if dt:
		dt.default_font = nunito


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	load_settings()
	apply_input_map()
	apply_language()
	_add_symbol_font()


func apply_input_map() -> void:
	for action in ACTIONS:
		if not InputMap.has_action(action):
			InputMap.add_action(action, 0.2)
		InputMap.action_erase_events(action)
		var keys: Array = bindings.get(action, ACTIONS[action][1])
		for k in keys:
			var ev := InputEventKey.new()
			ev.physical_keycode = int(k)
			InputMap.action_add_event(action, ev)
		for j in ACTIONS[action][2]:
			if action in ["throttle_up", "throttle_down"]:
				var ax := InputEventJoypadMotion.new()
				ax.axis = j
				ax.axis_value = 1.0
				InputMap.action_add_event(action, ax)
			else:
				var jb := InputEventJoypadButton.new()
				jb.button_index = j
				InputMap.action_add_event(action, jb)
	# Gamepad sticks for flight axes.
	_add_axis("pitch_up", JOY_AXIS_LEFT_Y, 1.0)
	_add_axis("pitch_down", JOY_AXIS_LEFT_Y, -1.0)
	_add_axis("roll_left", JOY_AXIS_LEFT_X, -1.0)
	_add_axis("roll_right", JOY_AXIS_LEFT_X, 1.0)
	_add_axis("yaw_left", JOY_AXIS_RIGHT_X, -1.0)
	_add_axis("yaw_right", JOY_AXIS_RIGHT_X, 1.0)


func _add_axis(action: String, axis: int, value: float) -> void:
	var ev := InputEventJoypadMotion.new()
	ev.axis = axis
	ev.axis_value = value
	InputMap.action_add_event(action, ev)


func rebind(action: String, keycode: int) -> void:
	bindings[action] = [keycode]
	apply_input_map()
	save_settings()


func reset_bindings() -> void:
	bindings.clear()
	apply_input_map()
	save_settings()


func key_names(action: String) -> String:
	var keys: Array = bindings.get(action, ACTIONS[action][1])
	var out := []
	for k in keys:
		out.append(OS.get_keycode_string(int(k)))
	return " / ".join(out)


func apply_language() -> void:
	TranslationServer.set_locale(language)


func use_touch() -> bool:
	if touch_controls == "on":
		return true
	if touch_controls == "off":
		return false
	return DisplayServer.is_touchscreen_available()


func speed_text(mps: float) -> String:
	if units == "kn":
		return "%d kn" % roundi(mps * 1.943844)
	return "%d km/h" % roundi(mps * 3.6)


func shadow_distance() -> float:
	match quality:
		"low": return 0.0
		"high": return 220.0
	return 120.0


func tree_density() -> float:
	match quality:
		"low": return 0.35
		"high": return 1.0
	return 0.7


func load_settings() -> void:
	var cfg := ConfigFile.new()
	if cfg.load(PATH) != OK:
		if OS.has_feature("web") and DisplayServer.is_touchscreen_available():
			quality = "low"
			view_distance = 4000.0
		return
	quality = cfg.get_value("g", "quality", quality)
	view_distance = cfg.get_value("g", "view_distance", view_distance)
	vol_master = cfg.get_value("a", "master", vol_master)
	vol_engine = cfg.get_value("a", "engine", vol_engine)
	vol_fx = cfg.get_value("a", "fx", vol_fx)
	mouse_sens = cfg.get_value("c", "mouse_sens", mouse_sens)
	invert_pitch = cfg.get_value("c", "invert_pitch", invert_pitch)
	language = cfg.get_value("u", "language", language)
	units = cfg.get_value("u", "units", units)
	day_speed = cfg.get_value("u", "day_speed", day_speed)
	touch_controls = cfg.get_value("c", "touch", touch_controls)
	show_tips = cfg.get_value("u", "tips", show_tips)
	bindings = cfg.get_value("c", "bindings", {})


func save_settings() -> void:
	var cfg := ConfigFile.new()
	cfg.set_value("g", "quality", quality)
	cfg.set_value("g", "view_distance", view_distance)
	cfg.set_value("a", "master", vol_master)
	cfg.set_value("a", "engine", vol_engine)
	cfg.set_value("a", "fx", vol_fx)
	cfg.set_value("c", "mouse_sens", mouse_sens)
	cfg.set_value("c", "invert_pitch", invert_pitch)
	cfg.set_value("u", "language", language)
	cfg.set_value("u", "units", units)
	cfg.set_value("u", "day_speed", day_speed)
	cfg.set_value("c", "touch", touch_controls)
	cfg.set_value("u", "tips", show_tips)
	cfg.set_value("c", "bindings", bindings)
	cfg.save(PATH)
	EventBus.settings_changed.emit()
