extends "res://tests/test_case.gd"
## Cargo loading, missions, rating, economy and save games.


func _cargo_plane() -> AircraftDesign:
	var d := AircraftDesign.from_dict(DB.presets.starter.design)
	d.parts[0].id = "ck_nose"       # nose cockpit with a 4-unit / 120 kg bay
	return d


func test_bays_and_fit() -> void:
	fresh_game()
	var d := _cargo_plane()
	var bays := CargoLogic.bays(d)
	check_eq(bays.size(), 1, "ein Laderaum")
	var hold: Array = []
	var f := CargoLogic.fit(d, hold, "holz", bays[0])
	check_eq(int(f.units), 0, "Holzstämme sind zu sperrig")
	check(String(f.reason).begins_with("Zu sperrig"), "mit Begründung")
	var got := CargoLogic.auto_load(d, hold, "kisten", 10, 0)
	check_eq(got, 4, "4 Kisten passen")
	check_eq(int(CargoLogic.fit(d, hold, "kisten", bays[0]).units), 0, "dann ist er voll")


func test_weight_limit() -> void:
	fresh_game()
	var d := _cargo_plane()
	var hold: Array = []
	var got := CargoLogic.auto_load(d, hold, "erz", 10, 0)
	var kg := float(DB.cargo.erz.kg)
	check(got * kg <= 120.0, "Gewichtsgrenze eingehalten (%d × %d kg)" % [got, kg])


func test_heavy_cargo_moves_com_and_takeoff() -> void:
	fresh_game()
	var d := _cargo_plane()
	var hold: Array = []
	CargoLogic.auto_load(d, hold, "werkzeug", 3, 0)
	var s0 := AircraftStats.compute(d)
	var s1 := AircraftStats.compute(d, {"cargo": CargoLogic.mass_points(d, hold)})
	check(s1.mass > s0.mass + 100.0, "schwerer")
	check(s1.v_takeoff > s0.v_takeoff, "höhere Abhebegeschwindigkeit")
	check(absf((s1.com as Vector3).z - (s0.com as Vector3).z) > 0.01, "Schwerpunkt verschoben")


func test_board_is_daily_and_deterministic() -> void:
	fresh_game()
	var a := MissionManager.board("ap_home")
	check(a.size() > 0, "Auftragsbrett nicht leer")
	var b := MissionManager.board("ap_home")
	check_eq(a, b, "am selben Tag gleich")
	for m in a:
		check(m.reward > 0, "Belohnung > 0")
		check(m.type == "weather" or m.type == "drop" or MissionManager.airport_available(m.to), "Ziel erreichbar: %s" % m.to)


func _delivery(units := 3, cargo := "kisten", timed := 0.0) -> Dictionary:
	return {"uid": GameState.next_mission_uid(), "type": "delivery", "name": "Lieferung", "cargo": cargo, "units": units,
		"delivered": 0, "from": "ap_home", "to": "ap_lighthouse", "stops": [], "reward": 300, "fp": 2,
		"time_limit": timed, "partial": false, "story": "", "target": {}, "par": 200.0, "distance": 2000.0}


func test_accept_load_deliver_pays_and_rates() -> void:
	fresh_game()
	GameState.design = _cargo_plane()
	var m := _delivery()
	check(MissionManager.accept(m), "angenommen")
	check_eq(MissionManager.pending_units(m, "ap_home"), 3, "3 warten")
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, "kisten", 3, m.uid)
	check_eq(MissionManager.pending_units(m, "ap_home"), 0, "alles geladen")
	var money := GameState.money
	var fp := GameState.fp
	var wrong := MissionManager.deliver_at("ap_fishing", 1.0)
	check(wrong.is_empty(), "falscher Flugplatz liefert nichts")
	var res := MissionManager.deliver_at("ap_lighthouse", 1.0)
	check_eq(res.size(), 1, "geliefert")
	check(res[0].done, "erledigt")
	check_eq(int(res[0].stars), 3, "schnell und sanft = 3 Sterne")
	check(GameState.money > money + 300, "bezahlt inkl. Bonus")
	check(GameState.fp > fp, "Forschungspunkte")
	check(GameState.missions_active.is_empty(), "nicht mehr aktiv")
	check(GameState.cargo_hold.is_empty(), "Laderaum leer")


func test_hard_landing_costs_a_star() -> void:
	fresh_game()
	GameState.design = _cargo_plane()
	var m := _delivery()
	MissionManager.accept(m)
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, "kisten", 3, m.uid)
	var res := MissionManager.deliver_at("ap_lighthouse", 3.0)
	check_eq(int(res[0].stars), 2, "harte Landung: 2 Sterne")


func test_spoiled_cargo_fails() -> void:
	fresh_game()
	GameState.design = _cargo_plane()
	var m := _delivery(2, "fisch", 60.0)
	MissionManager.accept(m)
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, "fisch", 2, m.uid, 60.0)
	GameState.cargo_hold[0].time_left = -1.0
	var money := GameState.money
	var res := MissionManager.deliver_at("ap_lighthouse", 1.0)
	check(res[0].failed, "verdorben = gescheitert")
	check_eq(GameState.money, money, "kein Geld")


func test_partial_delivery() -> void:
	fresh_game()
	GameState.design = _cargo_plane()
	var m := _delivery(8)
	m.partial = true
	MissionManager.accept(m)
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, "kisten", 8, m.uid)
	var res := MissionManager.deliver_at("ap_lighthouse", 1.0)
	check(not res[0].done, "nur teilweise")
	check(int(res[0].money) > 0, "anteilig bezahlt")
	check_eq(int(m.delivered), 4, "4 geliefert")
	check_eq(MissionManager.pending_units(m, "ap_home"), 4, "4 warten noch")


func test_economy() -> void:
	fresh_game()
	check_eq(Economy.format_money(1234), "1.234 T", "Geldformat")
	check_eq(Economy.format_money(-50), "-50 T", "negatives Geld")
	GameState.fuel = 0.0
	var money := GameState.money
	var got := Economy.buy_fuel("ap_home", 20.0)
	check_near(got, 20.0, "20 l getankt")
	check_eq(GameState.money, money - Economy.refuel_cost("ap_home", 20.0), "Treibstoff bezahlt")
	for g in Economy.goods_for_sale("ap_home"):
		check(Economy.trade_price("ap_home", g, true) <= Economy.trade_price("ap_home", g, false), "Verkauf am selben Ort nicht teurer: %s" % g)


func test_save_roundtrip() -> void:
	fresh_game()
	GameState.design = _cargo_plane()
	GameState.money = 4321
	GameState.fp = 17
	var m := _delivery()
	MissionManager.accept(m)
	CargoLogic.auto_load(GameState.design, GameState.cargo_hold, "kisten", 3, m.uid)
	GameState.blueprints.append({"name": "Test", "design": GameState.design.to_dict(), "thumb": ""})
	var text := JSON.stringify(GameState.to_dict())
	fresh_game()
	GameState.from_dict(JSON.parse_string(text))
	check_eq(GameState.money, 4321, "Geld")
	check_eq(GameState.fp, 17, "FP")
	check_eq(GameState.design.count(), 13, "Flugzeug")
	check_eq(GameState.design.parts[0].id, "ck_nose", "Teile")
	check_eq(GameState.missions_active.size(), 1, "Auftrag")
	check_eq(int(GameState.cargo_hold[0].units), 3, "Ladung")
	check_eq(GameState.blueprints.size(), 1, "Baupläne")
	var res := MissionManager.deliver_at("ap_lighthouse", 1.0)
	check(not res.is_empty() and res[0].done, "nach dem Laden noch lieferbar")
