extends Control
## Small card (top right) with the current tutorial step; collapsible, with a checklist while
## building. Hidden while a menu overlay is open.

var main: Node
var _panel: PanelContainer
var _title: Label
var _text: Label
var _list: VBoxContainer
var _hint: Label
var _body: VBoxContainer
var _toggle: Button
var _collapsed := false
var _timer := 0.0


func _ready() -> void:
	theme = UI.theme()
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	mouse_filter = Control.MOUSE_FILTER_IGNORE
	_panel = UI.panel(Color("eaf6f4"))
	add_child(_panel)
	var v := UI.vbox(4)
	_panel.add_child(v)
	var h := UI.hbox(6)
	v.add_child(h)
	_title = UI.label("", 16, Pal.TURQUOISE_DARK)
	_title.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	_title.autowrap_mode = TextServer.AUTOWRAP_WORD_SMART
	h.add_child(_title)
	_toggle = UI.button("−", func():
		_collapsed = not _collapsed
		_refresh(), 14)
	h.add_child(_toggle)
	_body = UI.vbox(4)
	v.add_child(_body)
	_text = UI.label("", 14, Pal.INK, true)
	_body.add_child(_text)
	_list = UI.vbox(0)
	_body.add_child(_list)
	_hint = UI.label("", 13, Pal.SLATE, true)
	_body.add_child(_hint)
	var skip := UI.button(tr("Tutorial überspringen"), Tutorial.skip, 13)
	skip.size_flags_horizontal = Control.SIZE_SHRINK_END
	_body.add_child(skip)
	EventBus.tutorial_event.connect(func(_id): _refresh())
	_refresh()


func _layout() -> void:
	var s := get_viewport_rect().size
	var hangar: bool = main != null and main.state == "hangar"
	var w := minf(300.0 if hangar else 330.0, s.x * 0.42)
	_panel.custom_minimum_size = Vector2(w, 0)
	_panel.size = Vector2(w, 0)
	_panel.reset_size()
	# flight: top right below the compass row; hangar: top left, below the hint lines
	if hangar:
		_panel.position = Vector2(10.0, 136.0)
	else:
		_panel.position = Vector2(s.x - w - 12.0, 64.0)


func _process(delta: float) -> void:
	var show: bool = Tutorial.active() and main != null and main.overlay == null and main.state in ["flight", "hangar"]
	visible = show
	if not show:
		return
	_timer -= delta
	if _timer <= 0.0:
		_timer = 0.5
		_refresh()


func _refresh() -> void:
	if not Tutorial.active():
		visible = false
		return
	var st := Tutorial.step()
	_title.text = tr("Tutorial %d/%d: %s") % [Tutorial.step_index() + 1, DB.tutorial.size(), tr(st.get("title", ""))]
	_toggle.text = "+" if _collapsed else "−"
	_body.visible = not _collapsed
	_text.text = tr(st.get("text", ""))
	_hint.text = tr(st.get("hint", ""))
	_hint.visible = _hint.text != ""
	UI.clear(_list)
	if st.get("id", "") == "build":
		var d: AircraftDesign = main.editor_model.design if main and main.editor_model else GameState.design
		for row in Tutorial.checklist(d):
			_list.add_child(UI.label(("✓ " if row[1] else "○ ") + row[0], 14, Pal.MOSS_DARK if row[1] else Pal.SLATE))
	_layout()
