extends Control
## Airport station: mission board, loading screen (with live CoM / take-off preview),
## fuel & workshop, trader, and doors to hangar, research and map.

signal closed()
signal open_hangar()
signal open_research()
signal open_map()

var ap_id := ""
var _tab := "missions"
var _body: VBoxContainer
var _tabs := {}
var _header: Label


func setup(airport_id: String, tab := "missions") -> void:
	ap_id = airport_id
	_tab = tab


func _ready() -> void:
	set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	theme = UI.theme()
	mouse_filter = Control.MOUSE_FILTER_STOP
	var bg := ColorRect.new()
	bg.color = Color(0.1, 0.15, 0.18, 0.5)
	bg.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	add_child(bg)
	var p := UI.panel()
	p.set_anchors_and_offsets_preset(Control.PRESET_FULL_RECT)
	p.offset_left = 30
	p.offset_top = 20
	p.offset_right = -30
	p.offset_bottom = -20
	add_child(p)
	var v := UI.vbox(8)
	p.add_child(v)
	var ap := DB.airport(ap_id)
	var top := UI.hbox(10)
	v.add_child(top)
	top.add_child(UI.title(tr(ap.name)))
	_header = UI.label("", 17, Pal.SLATE)
	top.add_child(_header)
	top.add_child(UI.spacer())
	top.add_child(UI.accent(UI.button(tr("Abflug"), func(): closed.emit(), 18), Pal.MOSS))
	var tabs := UI.hbox(6)
	v.add_child(tabs)
	for t in [["missions", "Aufträge"], ["load", "Beladen"], ["fuel", "Tanken & Werkstatt"], ["trade", "Händler"]]:   # i18n
		var b := UI.button(tr(t[1]), _show.bind(t[0]), 16)
		b.toggle_mode = true
		tabs.add_child(b)
		_tabs[t[0]] = b
	tabs.add_child(UI.spacer())
	if ap.get("hangar", false):
		tabs.add_child(UI.button(tr("Hangar"), func(): open_hangar.emit(), 16))
	tabs.add_child(UI.button(tr("Forschung"), func(): open_research.emit(), 16))
	tabs.add_child(UI.button(tr("Karte"), func(): open_map.emit(), 16))
	_body = UI.vbox(8)
	_body.size_flags_vertical = Control.SIZE_EXPAND_FILL
	v.add_child(_body)
	EventBus.money_changed.connect(func(_m): _refresh_header())
	_show(_tab)


func _unhandled_input(event: InputEvent) -> void:
	if event.is_action_pressed("pause"):
		closed.emit()
		get_viewport().set_input_as_handled()


func _refresh_header() -> void:
	var cap := GameState.fuel_capacity()
	_header.text = "%s · %d FP · %s %d/%d l" % [Economy.format_money(GameState.money) if not GameState.is_creative() else tr("Kreativ"), GameState.fp, tr("Tank"), roundi(GameState.fuel), roundi(cap)]


func _show(tab: String) -> void:
	_tab = tab
	for k in _tabs:
		_tabs[k].button_pressed = k == tab
	_refresh_header()
	UI.clear(_body)
	match tab:
		"missions": _missions()
		"load": _loading()
		"fuel": _fuel()
		"trade": _trade()


## The aircraft as it is right now (parts broken off in flight are missing until repaired).
static func eff_design() -> AircraftDesign:
	var d := GameState.design.duplicate_design()
	for q in GameState.lost_parts:
		d.remove(int(q.uid))
	return d


# ============================================================ missions
func _missions() -> void:
	var cols := UI.hbox(14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(cols)
	var left := UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(UI.label(tr("Auftragsbrett (neu jeden Tag)"), 18))
	var board_list := UI.vbox(6)
	left.add_child(UI.scroll(board_list, 300))
	if Story.active():
		board_list.add_child(story_box(ap_id))
	for m in Story.offers_for(ap_id):
		board_list.add_child(_mission_card(m, false))
	var board := MissionManager.board(ap_id)
	if board.is_empty():
		board_list.add_child(UI.label(tr("Heute keine Aufträge – schau morgen wieder vorbei."), 15, Pal.SLATE, true))
	for m in board:
		board_list.add_child(_mission_card(m, false))
	var right := UI.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(UI.label(tr("Deine Aufträge (%d/%d)") % [GameState.missions_active.size(), MissionManager.MAX_ACTIVE], 18))
	var act := UI.vbox(6)
	right.add_child(UI.scroll(act, 300))
	if GameState.missions_active.is_empty():
		act.add_child(UI.label(tr("Noch nichts angenommen."), 15, Pal.SLATE))
	for m in GameState.missions_active:
		act.add_child(_mission_card(m, true))


## Current chapter with its goals (also used in the pause menu).
static func story_box(here := "") -> Control:
	var p := UI.panel(Color("fde3d6"))
	var v := UI.vbox(2)
	p.add_child(v)
	var c := Story.chapter()
	v.add_child(UI.label(TranslationServer.translate("Kapitel %d: %s") % [Story.chapter_index() + 1, TranslationServer.translate(c.title)], 16, Pal.CORAL_DARK))
	for g in Story.goals():
		var done := Story.is_done(g.id)
		var t := ("✓ " if done else "○ ") + TranslationServer.translate(g.text)
		var prog := Story.progress_text(g)
		if prog != "" and not done:
			t += "  (%s)" % prog
		if not done and g.type == "mission":
			var from: String = g.mission.from
			if GameState.missions_active.any(func(x): return str(x.get("story", "")) == g.id):
				t += "  · " + TranslationServer.translate("angenommen")
			elif from != here:
				t += "  · " + TranslationServer.translate("Brett in %s") % TranslationServer.translate(DB.airport(from).name)
		if not done and g.type == "research":
			t += "  · " + TranslationServer.translate("Forschung")
		v.add_child(UI.label(t, 14, Pal.SLATE if done else Pal.INK, true))
	return p


func _mission_card(m: Dictionary, active: bool) -> Control:
	var story := str(m.get("story", "")) != ""
	var bg := Color(Pal.SAND_LIGHT, 0.9) if not active else Color("e3f2ee")
	if story:
		bg = Color("fde3d6")
	var p := UI.panel(bg)
	var v := UI.vbox(2)
	p.add_child(v)
	if story:
		var who := Story.character(str(m.get("who", "")))
		v.add_child(UI.label("★ " + tr("Geschichte") + ("" if who.is_empty() else " · " + tr(who.name)), 13, Pal.CORAL_DARK))
	var h := UI.hbox(8)
	v.add_child(h)
	var title := tr(m.name)
	if m.cargo != "":
		title += ": %d × %s" % [int(m.units), tr(DB.cargo[m.cargo].name)]
	var tl := UI.label(title, 16)
	tl.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	tl.clip_text = true
	h.add_child(tl)
	h.add_child(UI.label("%s · %d FP" % [Economy.format_money(int(m.reward)), int(m.fp)], 16, Pal.MOSS_DARK))
	var where := ""
	if m.type == "weather":
		where = tr("Messung über %s, Höhe %d m") % [_island_near(m.target.pos), int(m.target.pos[1])]
	elif m.type == "drop":
		where = tr("Abwurf über %s") % _island_near(m.target.pos)
	elif not m.stops.is_empty():
		var names: Array = []
		for s in m.stops:
			names.append(("✓ " if s.done else "") + tr(DB.airport(s.airport).name))
		where = tr("Stationen: ") + " → ".join(names)
	else:
		where = "%s → %s" % [tr(DB.airport(m.from).name), tr(DB.airport(m.to).name)]
	where += " · %.1f km" % (float(m.distance) / 1000.0)
	if float(m.time_limit) > 0.0:
		where += " · " + tr("Zeitlimit %s ab Beladung") % UI.time_text(float(m.time_limit))
	v.add_child(UI.label(where, 14, Pal.SLATE, true))
	if not active:
		v.add_child(UI.label(tr("Empfehlung: ") + MissionManager.recommendation(m), 13, Pal.SLATE, true))
	if m.cargo != "" and DB.cargo[m.cargo].cat in ["fragile", "passenger", "flammable", "perishable"]:
		v.add_child(UI.label(_cargo_hint(DB.cargo[m.cargo]), 13, Pal.CORAL_DARK, true))
	var row := UI.hbox(6)
	v.add_child(row)
	if active:
		var done := int(m.delivered)
		var aboard := 0
		for it in GameState.cargo_hold:
			if int(it.mission) == int(m.uid):
				aboard += int(it.units)
		if m.cargo != "":
			row.add_child(UI.label(tr("geliefert %d · an Bord %d · offen %d") % [done, aboard, maxi(0, int(m.units) - done - aboard)], 13, Pal.INK))
		row.add_child(UI.spacer())
		if MissionManager.pending_units(m, ap_id) > 0:
			row.add_child(UI.accent(UI.button(tr("Beladen"), _show.bind("load"), 14), Pal.TURQUOISE))
		row.add_child(UI.button(tr("Abbrechen"), func():
			MissionManager.abandon(int(m.uid))
			EventBus.toast.emit(tr("Auftrag abgebrochen"), "info")
			_show("missions"), 14))
	else:
		row.add_child(UI.spacer())
		row.add_child(UI.accent(UI.button(tr("Annehmen"), func():
			if MissionManager.accept(m):
				Sfx.play("coin")
				EventBus.toast.emit(tr("Auftrag angenommen: %s") % tr(m.name), "good")
				_show("load" if m.cargo != "" and m.from == ap_id else "missions")
			else:
				EventBus.toast.emit(tr("Höchstens %d Aufträge gleichzeitig") % MissionManager.MAX_ACTIVE, "warn"), 15), Pal.MOSS))
	return p


func _island_near(pos: Array) -> String:
	var best := ""
	var bd := INF
	for isl in DB.islands.values():
		var d := Vector2(pos[0] - isl.center[0], pos[2] - isl.center[1]).length()
		if d < bd:
			bd = d
			best = isl.name
	return tr(best)


func _cargo_hint(c: Dictionary) -> String:
	match c.cat:
		"fragile": return tr("Zerbrechlich: höchstens %.1f g und sanft landen (Sinkrate unter %.1f m/s)") % [float(c.max_g), float(c.max_sink)]
		"passenger": return tr("Passagiere mögen ruhige Flüge – wenig g, keine Turbulenzen")
		"flammable": return tr("Brennbar: Bei einer Bruchlandung ist alles verloren")
		"perishable": return tr("Verderblich: Die Zeit läuft ab der Beladung")
	return ""


# ============================================================ loading
func _loading() -> void:
	var design := eff_design()
	var hold: Array = GameState.cargo_hold
	var cols := UI.hbox(14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(cols)
	# --- left: cargo waiting here
	var left := UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(UI.label(tr("Fracht am Flugplatz"), 18))
	var avail := UI.vbox(6)
	left.add_child(UI.scroll(avail, 300))
	var any := false
	for m in GameState.missions_active:
		var pend := MissionManager.pending_units(m, ap_id)
		if pend <= 0:
			continue
		any = true
		var c: Dictionary = DB.cargo[m.cargo]
		var row := UI.hbox(6)
		var l := UI.label("%s × %d  [%s]\n%s" % [tr(c.name), pend, tr(m.name), _unit_text(c)], 14)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		for n in [1, 5]:
			row.add_child(UI.button("+%d" % n, _load.bind(m, n), 14))
		row.add_child(UI.accent(UI.button(tr("Alles"), _load.bind(m, pend), 14), Pal.TURQUOISE))
		avail.add_child(row)
	if not any:
		avail.add_child(UI.label(tr("Hier wartet keine Fracht für deine Aufträge. Nimm am Auftragsbrett einen an oder kaufe Waren beim Händler."), 15, Pal.SLATE, true))
	# --- right: bays, hold and preview
	var right := UI.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(UI.label(tr("Frachträume"), 18))
	var bays := CargoLogic.bays(design)
	if bays.is_empty():
		right.add_child(UI.label(tr("Dein Flugzeug hat keinen Frachtraum. Baue im Hangar ein Frachtsegment oder einen Frachtbehälter ein."), 15, Pal.CORAL_DARK, true))
	for b in bays:
		var u := CargoLogic.usage(hold, b.uid)
		right.add_child(UI.label("%s: %d/%d %s · %d/%d kg" % [tr(b.name), roundi(u.vol), roundi(b.vol), tr("Einh."), roundi(u.kg), roundi(b.kg)], 14))
		var bar := ProgressBar.new()
		bar.max_value = 1.0
		bar.value = maxf(u.vol / maxf(b.vol, 0.01), u.kg / maxf(b.kg, 0.01))
		bar.show_percentage = false
		bar.custom_minimum_size.y = 12
		right.add_child(bar)
	var seats := CargoLogic.seats(design)
	if int(seats.count) > 0:
		right.add_child(UI.label(tr("Passagiersitze: %d/%d belegt") % [CargoLogic.passengers_loaded(hold), int(seats.count)], 14))
	var hl := UI.vbox(4)
	right.add_child(UI.scroll(hl, 120))
	for i in hold.size():
		var it: Dictionary = hold[i]
		var c: Dictionary = DB.cargo[it.cargo]
		var row := UI.hbox(6)
		var owner := tr("eigene Ware") if int(it.mission) == 0 else tr(MissionManager.find_active(int(it.mission)).get("name", ""))
		var lab := UI.label("%s × %d (%s)" % [tr(c.name), int(it.units), owner], 14)
		lab.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(lab)
		if int(it.mission) != 0 and MissionManager.find_active(int(it.mission)).get("from", "") == ap_id:
			row.add_child(UI.button(tr("Ausladen"), func():
				CargoLogic.unload(GameState.cargo_hold, i, int(it.units))
				_show("load"), 13))
		hl.add_child(row)
	right.add_child(_preview(design, hold))


func _unit_text(c: Dictionary) -> String:
	var t := tr("je %d kg, %s Einh.") % [int(c.kg), str(c.vol)]
	if c.has("min_bay"):
		t += " · " + tr("Laderaum ab %d Einh.") % int(c.min_bay)
	return t


func _load(m: Dictionary, n: int) -> void:
	var design := eff_design()
	var n2 := mini(n, MissionManager.pending_units(m, ap_id))
	var got := CargoLogic.auto_load(design, GameState.cargo_hold, m.cargo, n2, int(m.uid), float(m.time_limit))
	if got <= 0:
		Sfx.play("error")
		var reason := "Kein Laderaum"   # i18n
		var bs := CargoLogic.bays(design)
		if not bs.is_empty() or DB.cargo[m.cargo].cat == "passenger":
			reason = CargoLogic.fit(design, GameState.cargo_hold, m.cargo, bs[0] if not bs.is_empty() else {}).reason
		EventBus.toast.emit(tr(reason), "warn")
	else:
		Sfx.play("pop")
		EventBus.tutorial_event.emit("cargo_loaded")
	_show("load")


func _preview(design: AircraftDesign, hold: Array) -> Control:
	var cap := maxf(GameState.fuel_capacity(), 0.01)
	var empty := AircraftStats.compute(design, {"fuel_frac": GameState.fuel / cap})
	var loaded := AircraftStats.compute(design, {"fuel_frac": GameState.fuel / cap, "cargo": CargoLogic.mass_points(design, hold)})
	var p := UI.panel(Color(Pal.SAND_LIGHT, 0.9))
	var v := UI.vbox(2)
	p.add_child(v)
	v.add_child(UI.label(tr("Vorschau mit Ladung"), 16))
	v.add_child(UI.label(tr("Masse: %d kg (+%d kg Fracht)") % [roundi(loaded.mass), roundi(loaded.mass - empty.mass)], 14))
	v.add_child(UI.label(tr("Abheben bei %s (leer %s)") % [Settings.speed_text(loaded.v_takeoff), Settings.speed_text(empty.v_takeoff)], 14))
	var ap := DB.airport(ap_id)
	var roll := 0.0
	if loaded.thrust > 0.0 and loaded.v_takeoff > 0.0:
		var a := maxf(loaded.thrust * 0.75 / loaded.mass - 0.3, 0.05)
		roll = loaded.v_takeoff * loaded.v_takeoff / (2.0 * a)
	var col := Pal.INK if roll < float(ap.length) * 0.8 else Pal.BAD
	v.add_child(UI.label(tr("Startstrecke ca. %d m (Piste %d m)") % [roundi(roll), int(ap.length)], 14, col))
	var dz: float = (loaded.com as Vector3).z - (loaded.col as Vector3).z
	var dz0: float = (empty.com as Vector3).z - (empty.col as Vector3).z
	if absf(dz - dz0) > 0.15:
		Tutorial.tip("heavy_cargo")
	var com_text := tr("Schwerpunkt %.2f m vor dem Auftrieb") % -dz if dz < 0 else tr("Schwerpunkt %.2f m HINTER dem Auftrieb – instabil!") % dz
	v.add_child(UI.label(com_text + "  (" + tr("leer %+.2f m") % -dz0 + ")", 14, Pal.BAD if dz > 0.05 else Pal.INK))
	for w in loaded.warnings:
		if not empty.warnings.has(w):
			v.add_child(UI.label("⚠ " + tr(w), 14, Pal.BAD))
	return p


# ============================================================ fuel & workshop
func _fuel() -> void:
	var cap := GameState.fuel_capacity()
	var price := Economy.fuel_price(ap_id)
	_body.add_child(UI.label(tr("Treibstoffpreis hier: %.2f T pro Liter") % price, 17))
	_body.add_child(UI.label(tr("Tank: %d von %d Litern") % [roundi(GameState.fuel), roundi(cap)], 16))
	var bar := ProgressBar.new()
	bar.max_value = maxf(cap, 0.01)
	bar.value = GameState.fuel
	bar.custom_minimum_size = Vector2(400, 18)
	bar.show_percentage = false
	_body.add_child(bar)
	var row := UI.hbox(8)
	_body.add_child(row)
	var missing := maxf(cap - GameState.fuel, 0.0)
	for n in [10.0, 50.0]:
		row.add_child(UI.button(tr("+%d l (%s)") % [int(n), Economy.format_money(Economy.refuel_cost(ap_id, minf(n, missing)))], _buy_fuel.bind(n), 15))
	row.add_child(UI.accent(UI.button(tr("Volltanken (%s)") % Economy.format_money(Economy.refuel_cost(ap_id, missing)), _buy_fuel.bind(missing), 15), Pal.MOSS))
	if GameState.battery_capacity() > 0.0:
		_body.add_child(UI.label(tr("Akku: %d von %d kWh – wird beim Tanken mitgeladen (%s)") % [roundi(GameState.battery), roundi(GameState.battery_capacity()), Economy.format_money(Economy.charge_cost())], 15))
	_body.add_child(UI.spacer(false))
	_body.add_child(UI.label(tr("Werkstatt"), 18))
	if GameState.lost_parts.is_empty():
		_body.add_child(UI.label(tr("Dein Flugzeug ist heil."), 15, Pal.SLATE))
	else:
		var names: Array = GameState.lost_parts.map(func(q): return tr(DB.part(q.id).name))
		_body.add_child(UI.label(tr("Abgebrochen: ") + ", ".join(names), 15, Pal.CORAL_DARK, true))
		var cost := Economy.repair_cost()
		_body.add_child(UI.accent(UI.button(tr("Reparieren (%s)") % Economy.format_money(cost), func():
			if GameState.spend(cost):
				GameState.lost_parts.clear()
				Sfx.play("coin")
				EventBus.toast.emit(tr("Repariert – wie neu!"), "good")
			else:
				EventBus.toast.emit(tr("Nicht genug Geld"), "warn")
			_show("fuel"), 16), Pal.MOSS))


func _buy_fuel(litres: float) -> void:
	var got := Economy.buy_fuel(ap_id, litres)
	if got <= 0.0 and litres > 0.0:
		EventBus.toast.emit(tr("Nicht genug Geld") if GameState.fuel < GameState.fuel_capacity() else tr("Der Tank ist voll"), "warn")
	else:
		Sfx.play("coin")
	_show("fuel")


# ============================================================ trader
func _trade() -> void:
	_body.add_child(UI.label(tr("Waren günstig kaufen, anderswo teurer verkaufen. Preise ändern sich täglich."), 15, Pal.SLATE, true))
	var cols := UI.hbox(14)
	cols.size_flags_vertical = Control.SIZE_EXPAND_FILL
	_body.add_child(cols)
	var left := UI.vbox(6)
	left.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(left)
	left.add_child(UI.label(tr("Angebot"), 18))
	var sale := Economy.goods_for_sale(ap_id)
	if sale.is_empty():
		left.add_child(UI.label(tr("Hier gibt es nichts Günstiges."), 15, Pal.SLATE))
	for g in sale:
		var c: Dictionary = DB.cargo[g]
		var price := Economy.trade_price(ap_id, g, false)
		var row := UI.hbox(6)
		var l := UI.label("%s – %s / %s" % [tr(c.name), Economy.format_money(price), tr("Stück")], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		for n in [1, 5]:
			row.add_child(UI.button(tr("Kaufen %d") % n, _buy_goods.bind(g, n), 14))
		left.add_child(row)
	var right := UI.vbox(6)
	right.size_flags_horizontal = Control.SIZE_EXPAND_FILL
	cols.add_child(right)
	right.add_child(UI.label(tr("Eigene Waren an Bord"), 18))
	var own := false
	for i in GameState.cargo_hold.size():
		var it: Dictionary = GameState.cargo_hold[i]
		if int(it.mission) != 0:
			continue
		own = true
		var c: Dictionary = DB.cargo[it.cargo]
		var sp := Economy.trade_price(ap_id, it.cargo, true)
		var row := UI.hbox(6)
		var l := UI.label("%s × %d – %s %s" % [tr(c.name), int(it.units), tr("Verkauf je"), Economy.format_money(sp)], 15)
		l.size_flags_horizontal = Control.SIZE_EXPAND_FILL
		row.add_child(l)
		if int(it.get("paid", 0)) > 0:
			var gain := sp - int(it.paid)
			row.add_child(UI.label(("+" if gain >= 0 else "") + Economy.format_money(gain), 14, Pal.MOSS_DARK if gain >= 0 else Pal.BAD))
		row.add_child(UI.accent(UI.button(tr("Alles verkaufen"), func():
			var n := int(it.units)
			GameState.add_money(sp * n)
			CargoLogic.unload(GameState.cargo_hold, i, n)
			GameState.stats["trade"] = int(GameState.stats.get("trade", 0)) + sp * n
			Sfx.play("coin")
			_show("trade"), 14), Pal.MOSS))
		right.add_child(row)
	if not own:
		right.add_child(UI.label(tr("Keine eigenen Waren an Bord."), 15, Pal.SLATE))


func _buy_goods(g: String, n: int) -> void:
	var price := Economy.trade_price(ap_id, g, false)
	n = mini(n, GameState.money / maxi(price, 1)) if not GameState.is_creative() else n
	if n <= 0:
		EventBus.toast.emit(tr("Nicht genug Geld"), "warn")
		return
	var got := CargoLogic.auto_load(eff_design(), GameState.cargo_hold, g, n, 0)
	if got <= 0:
		EventBus.toast.emit(tr("Kein Platz im Frachtraum"), "warn")
		return
	GameState.spend(price * got)
	for it in GameState.cargo_hold:
		if it.cargo == g and int(it.mission) == 0:
			it.paid = price
	Sfx.play("coin")
	_show("trade")
