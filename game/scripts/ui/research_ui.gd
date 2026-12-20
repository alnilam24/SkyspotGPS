extends Control
## Research tree: one column per branch, nodes ordered by depth. Click a node for details.

signal closed()

var _cols: HBoxContainer
var _detail: VBoxContainer
var _header: Label
var _sel := ""


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.15, 0.18, 0.55)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var p := UI.panel()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 24
	p.offset_top = 20
	p.offset_right = -24
	p.offset_bottom = -20
	add_child(p)
	var v := UI.vbox(8)
	p.add_child(v)
	var top := UI.hbox(10)
	v.add_child(top)
	top.add_child(UI.title(tr("Forschung")))
	_header = UI.label("", 18, Pal.SLATE)
	top.add_child(_header)
	top.add_child(UI.spacer())
	top.add_child(UI.button(tr("Schließen"), func(): closed.emit(), 16))
	_cols = UI.hbox(8)
	_cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	var sc := ScrollContainer.new()
	sc.size_flags_vertical = Control.SIZE_EXPAND_FILL
	sc.vertical_scroll_mode = ScrollContainer.SCROLL_MODE_AUTO
	_cols.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	sc.add_child(_cols)
	v.add_child(sc)
	var dp := UI.panel(Color(Pal.SAND_LIGHT, 0.9))
	dp.custom_minimum_size.y = 150
	v.add_child(dp)
	_detail = UI.vbox(4)
	dp.add_child(_detail)
	EventBus.research_unlocked.connect(func(_i): _refresh())
	_refresh()


func _depth(id: String, memo: Dictionary) -> int:
	if memo.has(id):
		return memo[id]
	var d := 0
	for r in DB.research[id].get("requires", []):
		d = maxi(d, _depth(r, memo) + 1)
	memo[id] = d
	return d


func _refresh() -> void:
	_header.text = tr("%d FP · %s") % [GameState.fp, Economy.format_money(GameState.money) if not GameState.is_creative() else tr("Kreativ")]
	UI.clear(_cols)
	var memo := {}
	for br in Research.branches():
		var col := UI.vbox(6)
		col.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		col.custom_minimum_size.x = 180
		col.add_child(UI.label(tr(br), 18, Pal.INK))
		var ids: Array = DB.research_order.filter(func(i): return DB.research[i].branch == br)
		ids.sort_custom(func(a, b): return _depth(a, memo) < _depth(b, memo))
		for id in ids:
			col.add_child(_node_button(id))
		_cols.add_child(col)
	_show(_sel)


func _node_button(id: String) -> Button:
	var r: Dictionary = DB.research[id]
	var st := Research.state(id)
	var b := Button.new()
	b.focus_mode = Control.FOCUS_NONE
	b.clip_text = true
	b.custom_minimum_size = Vector2(170, 52)
	b.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	var cost := tr("%d FP") % int(r.cost_fp)
	if int(r.cost_money) > 0:
		cost += " · " + Economy.format_money(int(r.cost_money))
	var mark := ""
	match st:
		"done": mark = "✓ "
		"locked": mark = "● "
	b.text = "%s%s\n%s" % [mark, tr(r.name), tr("erforscht") if st == "done" else cost]
	b.add_theme_font_size_override("font_size", 14)
	var col := Color("ddd6c8")
	match st:
		"done": col = Color("bfe0b0")
		"available": col = Pal.TURQUOISE if Research.can_unlock(id) else Pal.SAND_LIGHT
	var border := Pal.INK if id == _sel else col.darkened(0.25)
	b.add_theme_stylebox_override("normal", UI.box(col, 10, border, 3 if id == _sel else 1))
	b.add_theme_stylebox_override("hover", UI.box(col.lightened(0.12), 10, Pal.INK, 2))
	b.add_theme_stylebox_override("pressed", UI.box(col, 10, Pal.INK, 3))
	b.add_theme_color_override("font_color", Pal.INK)
	b.add_theme_color_override("font_hover_color", Pal.INK)
	b.pressed.connect(func():
		Sfx.play("click")
		_sel = id
		_refresh())
	return b


func _show(id: String) -> void:
	UI.clear(_detail)
	if id == "":
		_detail.add_child(UI.label(tr("Wähle einen Knoten. Forschungspunkte (FP) gibt es für Aufträge, Sterne und Entdeckungen."), 16, Pal.SLATE, true))
		return
	var r: Dictionary = DB.research[id]
	var st := Research.state(id)
	var h := UI.hbox(10)
	_detail.add_child(h)
	h.add_child(UI.label(tr(r.name), 20))
	h.add_child(UI.spacer())
	if st == "available":
		var b := UI.accent(UI.button(tr("Erforschen (%d FP, %s)") % [int(r.cost_fp), Economy.format_money(int(r.cost_money))], func():
			if Research.unlock(id):
				Sfx.play("jingle")
				EventBus.toast.emit(tr("„%s“ erforscht!") % tr(r.name), "good")
			else:
				Sfx.play("error")
				EventBus.toast.emit(tr("Nicht genug Forschungspunkte oder Geld."), "warn"), 16), Pal.MOSS)
		b.disabled = not Research.can_unlock(id)
		h.add_child(b)
	_detail.add_child(UI.label(tr(r.desc), 15, Pal.INK, true))
	var lines: Array = []
	var parts: Array = r.get("parts", [])
	if not parts.is_empty():
		lines.append(tr("Teile: ") + ", ".join(parts.map(func(p): return tr(DB.part(p).get("name", p)))))
	var isl: Array = r.get("islands", [])
	if not isl.is_empty():
		lines.append(tr("Seekarten: ") + ", ".join(isl.map(func(i): return tr(DB.islands.get(i, {}).get("name", i)))))
	var req: Array = r.get("requires", [])
	if not req.is_empty():
		lines.append(tr("Benötigt: ") + ", ".join(req.map(func(q): return ("✓ " if GameState.research_done.has(q) else "") + tr(DB.research[q].name))))
	for l in lines:
		_detail.add_child(UI.label(l, 14, Pal.SLATE, true))
