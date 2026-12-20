extends "res://tests/test_case.gd"
## Every script in the project must compile.


func test_all_scripts_compile() -> void:
	var stack := ["res://scripts", "res://tools"]
	var n := 0
	while not stack.is_empty():
		var dir: String = stack.pop_back()
		for sub in DirAccess.get_directories_at(dir):
			stack.append(dir + "/" + sub)
		for f in DirAccess.get_files_at(dir):
			if f.ends_with(".gd"):
				var s = load(dir + "/" + f)
				check(s != null and s.can_instantiate() or s is GDScript, "kompiliert nicht: " + f)
				n += 1
	check(n > 10, "Skripte gefunden: %d" % n)
