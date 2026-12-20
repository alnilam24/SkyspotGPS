extends Node
## Developer tool: renders the game and writes screenshots (run under Xvfb).
## godot --path . --rendering-driver opengl3 res://tools/shot.tscn -- out=/tmp/x secs=6 press=throttle_up@1-99,pitch_up@8-12

var out := "user://shot"
var secs := 6.0
var shots := [3.0]
var presses: Array = []
var t := 0.0
var idx := 0


func _ready() -> void:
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
			"press":
				for p in kv[1].split(","):
					var bits := p.split("@")
					var r := bits[1].split("-")
					presses.append([bits[0], float(r[0]), float(r[1])])
	var scene_path := "res://scenes/main.tscn"
	add_child(load(scene_path).instantiate())


func _process(delta: float) -> void:
	t += delta
	for p in presses:
		if t >= p[1] and t < p[2]:
			Input.action_press(p[0])
		elif t >= p[2] and Input.is_action_pressed(p[0]):
			Input.action_release(p[0])
	if idx < shots.size() and t >= shots[idx]:
		var img := get_viewport().get_texture().get_image()
		img.save_png("%s_%d.png" % [out, idx])
		print("shot ", idx, " at ", t)
		idx += 1
	if t >= secs:
		get_tree().quit()
