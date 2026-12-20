extends Node
## Runs all tests/test_*.gd. Start headless:
##   godot --headless --path game --fixed-fps 60 res://tests/run_tests.tscn [-- filter]
## Exit code 0 only if at least one test ran and none failed.


class ErrorCounter extends Logger:
	var count := 0
	var last := ""
	func _log_error(_function: String, file: String, line: int, code: String, rationale: String, _editor_notify: bool, error_type: int, _script_backtrace: Array[ScriptBacktrace]) -> void:
		if error_type == ERROR_TYPE_WARNING:
			return
		count += 1
		last = "%s (%s:%d)" % [rationale if rationale != "" else code, file, line]


var errors := ErrorCounter.new()


func _ready() -> void:
	OS.add_logger(errors)
	await get_tree().process_frame
	var filter := ""
	var args := OS.get_cmdline_user_args()
	if args.size() > 0:
		filter = args[0]
	var total := 0
	var failed := 0
	var files := Array(DirAccess.get_files_at("res://tests"))
	files.sort()
	for file in files:
		if not (file.begins_with("test_") and file.ends_with(".gd")) or file == "test_case.gd":
			continue
		if filter != "" and not filter in file:
			continue
		var script: GDScript = load("res://tests/" + file)
		if script == null or not script.can_instantiate():
			printerr("FEHLER  %s lässt sich nicht laden" % file)
			failed += 1
			continue
		for m in script.get_script_method_list():
			if not m.name.begins_with("test_"):
				continue
			total += 1
			var t = script.new()
			t.tree = get_tree()
			t.root = self
			var before := errors.count
			await t.call(m.name)
			if errors.count > before:
				t.failures.append("Skriptfehler: " + errors.last)
			if t.failures.is_empty():
				print("ok      %s > %s" % [file, m.name])
			else:
				failed += 1
				printerr("FEHLER  %s > %s: %s" % [file, m.name, "; ".join(t.failures)])
	print("%d Tests, %d fehlgeschlagen" % [total, failed])
	get_tree().quit(1 if failed > 0 or total == 0 else 0)
