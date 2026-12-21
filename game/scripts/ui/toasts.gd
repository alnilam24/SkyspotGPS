extends Control
## Short messages at the bottom centre (EventBus.toast), shown over every screen.


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	theme = UI.theme()
	var box := UI.vbox(6)
	box.name = "Box"
	UI.place(box, Vector2(0.5, 1), Vector2(-260, -170), Vector2(520, 0))
	box.grow_vertical = Control.GROW_DIRECTION_BEGIN
	box.mouse_filter = Control.MOUSE_FILTER_IGNORE
	add_child(box)
	EventBus.toast.connect(toast)


func toast(text: String, kind := "info") -> void:
	if text == "":
		return
	var box: VBoxContainer = $Box
	var col := Color(Pal.CREAM, 0.95)
	match kind:
		"bad": col = Color("ffe1d6")
		"warn": col = Color("fff0c8")
		"good": col = Color("dff3ea")
		"tip": col = Color("d8f0ee")
	var p := UI.panel(col)
	p.mouse_filter = Control.MOUSE_FILTER_IGNORE
	var l := UI.label((tr("Tipp: ") + text) if kind == "tip" else text, 17, Pal.INK, true)
	l.horizontal_alignment = HORIZONTAL_ALIGNMENT_CENTER
	p.add_child(l)
	box.add_child(p)
	while box.get_child_count() > 4:
		box.get_child(0).free()
	var tw := p.create_tween()
	tw.tween_interval(9.0 if kind == "tip" else 4.0)
	tw.tween_property(p, "modulate:a", 0.0, 0.6)
	tw.tween_callback(p.queue_free)
