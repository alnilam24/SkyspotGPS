extends Node
## Saving to user:// (IndexedDB in the browser), plus export/import as a file.

const PATH := "user://spielstand.json"
const CREATIVE_PATH := "user://kreativ.json"

signal imported(ok: bool)

var _import_poll := false


func save_path() -> String:
	return CREATIVE_PATH if GameState.mode == "creative" else PATH


func has_save() -> bool:
	return FileAccess.file_exists(PATH)


func save_game() -> bool:
	if GameState.mode == "challenge":
		return false
	var f := FileAccess.open(save_path(), FileAccess.WRITE)
	if f == null:
		push_warning("Speichern fehlgeschlagen")
		return false
	f.store_string(JSON.stringify(GameState.to_dict()))
	f.close()
	_sync_web()
	return true


func load_game(path := PATH) -> bool:
	if not FileAccess.file_exists(path):
		return false
	var f := FileAccess.open(path, FileAccess.READ)
	var d = JSON.parse_string(f.get_as_text())
	if typeof(d) != TYPE_DICTIONARY:
		return false
	GameState.from_dict(d)
	return true


func load_text(text: String) -> bool:
	var d = JSON.parse_string(text)
	if typeof(d) != TYPE_DICTIONARY or not d.has("version"):
		return false
	GameState.from_dict(d)
	save_game()
	return true


func export_text() -> String:
	return JSON.stringify(GameState.to_dict(), "\t")


## Offers the save game as a download (browser) or writes it next to user:// (desktop).
func export_file() -> String:
	var text := export_text()
	if OS.has_feature("web"):
		JavaScriptBridge.download_buffer(text.to_utf8_buffer(), "wolkenwerkstatt-spielstand.json", "application/json")
		return "Download gestartet"   # i18n
	var p := "user://wolkenwerkstatt-export.json"
	var f := FileAccess.open(p, FileAccess.WRITE)
	f.store_string(text)
	f.close()
	return ProjectSettings.globalize_path(p)


## Opens a file picker (browser only). Emits `imported` when done.
func import_file() -> void:
	if not OS.has_feature("web"):
		var p := "user://wolkenwerkstatt-export.json"
		if FileAccess.file_exists(p):
			var f := FileAccess.open(p, FileAccess.READ)
			imported.emit(load_text(f.get_as_text()))
		else:
			imported.emit(false)
		return
	JavaScriptBridge.eval("""
		window.__ww_import = null;
		var inp = document.createElement('input');
		inp.type = 'file'; inp.accept = '.json,application/json';
		inp.onchange = function(e) {
			var file = e.target.files[0];
			if (!file) { window.__ww_import = ''; return; }
			var r = new FileReader();
			r.onload = function() { window.__ww_import = r.result; };
			r.readAsText(file);
		};
		inp.click();
	""", true)
	_import_poll = true


func _process(_d: float) -> void:
	if not _import_poll:
		return
	var v = JavaScriptBridge.eval("window.__ww_import", true)
	if v == null:
		return
	_import_poll = false
	JavaScriptBridge.eval("window.__ww_import = null;", true)
	imported.emit(str(v) != "" and load_text(str(v)))


func _sync_web() -> void:
	# Godot syncs user:// to IndexedDB on its own; nothing extra needed.
	pass


func _notification(what: int) -> void:
	if what == NOTIFICATION_WM_CLOSE_REQUEST:
		save_game()
