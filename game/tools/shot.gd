extends Node
## Developer tool: renders the game and writes screenshots (run under Xvfb).
## godot --path . --rendering-driver opengl3 res://tools/shot.tscn -- out=/tmp/x secs=6 press=throttle_up@1-99,pitch_up@8-12

var out := "user://shot"
var secs := 6.0
var shots := [3.0]
var presses: Array = []
var calls: Array = []       # [time, method, arg]
var main: Node
var mouse_at := Vector2(-1, -1)
var t := 0.0
var idx := 0


func _ready() -> void:
	process_mode = Node.PROCESS_MODE_ALWAYS
	for a in OS.get_cmdline_user_args():
		var kv := a.split("=", true, 1)
		if kv.size() < 2:
			continue
		match kv[0]:
			"out": out = kv[1]
			"secs": secs = float(kv[1])
			"shots":
				shots = []
				for s in kv[1].split(","):
					shots.append(float(s))
			"do":
				for c in kv[1].split(","):
					var bits := c.split("@")
					var m := bits[0].split(":", true, 1)
					calls.append([float(bits[1]) if bits.size() > 1 else 0.5, m[0], m[1] if m.size() > 1 else ""])
			"move":
				var xy := kv[1].split(",")
				mouse_at = Vector2(float(xy[0]), float(xy[1]))
			"press":
				for p in kv[1].split(","):
					var bits := p.split("@")
					var r := bits[1].split("-")
					presses.append([bits[0], float(r[0]), float(r[1])])
	var scene_path := "res://scenes/main.tscn"
	main = load(scene_path).instantiate()
	add_child(main)


func _process(delta: float) -> void:
	t += delta
	for c in calls.duplicate():
		if t >= c[0]:
			calls.erase(c)
			var target: Object = main
			var meth: String = c[1]
			if meth.begins_with("ui."):
				target = main.editor_ui
				meth = meth.substr(3)
			elif meth.begins_with("hangar."):
				target = main.hangar
				meth = meth.substr(7)
			if c[2] == "":
				target.call(meth)
			else:
				target.call(meth, c[2])
	for p in presses:
		if t >= p[1] and t < p[2]:
			Input.action_press(p[0])
		elif t >= p[2] and Input.is_action_pressed(p[0]):
			Input.action_release(p[0])
	if mouse_at.x >= 0.0 and main.get("hangar") != null and main.hangar != null and t > 5.5:
		main.hangar.call("_update_hover", mouse_at)
	if idx < shots.size() and t >= shots[idx]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%d.png" % [out, idx])
		print("shot ", idx, " at ", t)
		idx += 1
	if t >= secs:
		get_tree().quit()
