class_name CargoLogic
## Cargo bays and loading. Works on a design and a hold (Array of item dicts):
## item: {cargo, units, mission (uid, 0 = own trade goods), bay (part uid, -1 = seat), time_left, age,
##        damaged, comfort, paid}


static func bays(design: AircraftDesign) -> Array:
	var out: Array = []
	for p in design.parts:
		var v := PartGeo.cargo_vol(p)
		if v > 0.0:
			var bx: Array = PartGeo.box(p)
			out.append({"uid": p.uid, "name": DB.part(p.id).name, "vol": v, "kg": PartGeo.cargo_kg(p), "pos": (bx[0] as Transform3D).origin})
	return out


static func seats(design: AircraftDesign) -> Dictionary:
	## Passenger seats: {count, pos}
	var n := 0
	var pos := Vector3.ZERO
	for p in design.parts:
		var c := int(DB.part(p.id).get("passengers", 0))
		if c > 0:
			n += c
			pos = PartGeo.xform(p).origin
	return {"count": n, "pos": pos}


static func usage(hold: Array, bay_uid: int) -> Dictionary:
	var vol := 0.0
	var kg := 0.0
	for it in hold:
		if int(it.bay) == bay_uid:
			var c: Dictionary = DB.cargo[it.cargo]
			vol += float(c.vol) * int(it.units)
			kg += float(c.kg) * int(it.units)
	return {"vol": vol, "kg": kg}


static func passengers_loaded(hold: Array) -> int:
	var n := 0
	for it in hold:
		if DB.cargo[it.cargo].cat == "passenger":
			n += int(it.units)
	return n


## How many units of a cargo fit into a bay right now (0 with a reason if none).
static func fit(design: AircraftDesign, hold: Array, cargo_id: String, bay: Dictionary) -> Dictionary:
	var c: Dictionary = DB.cargo[cargo_id]
	if c.cat == "passenger":
		var free := int(seats(design).count) - passengers_loaded(hold)
		return {"units": maxi(free, 0), "reason": "" if free > 0 else "Keine freien Sitzplätze"}   # i18n
	if bay.is_empty():
		return {"units": 0, "reason": "Kein Laderaum"}   # i18n
	if c.has("min_bay") and float(bay.vol) < float(c.min_bay):
		return {"units": 0, "reason": TranslationServer.translate("Zu sperrig für diesen Laderaum (braucht %d Einheiten)") % int(c.min_bay)}
	var u := usage(hold, bay.uid)
	var by_vol := int(floor((float(bay.vol) - u.vol) / maxf(float(c.vol), 0.001)))
	var by_kg := int(floor((float(bay.kg) - u.kg) / float(c.kg)))
	var n := maxi(mini(by_vol, by_kg), 0)
	var reason := ""
	if n == 0:
		reason = "Laderaum voll" if by_vol <= 0 else "Zu schwer für diesen Laderaum"   # i18n
	return {"units": n, "reason": reason}


static func load_cargo(design: AircraftDesign, hold: Array, cargo_id: String, units: int, mission_uid: int, bay_uid: int, time_limit := 0.0) -> int:
	var c: Dictionary = DB.cargo[cargo_id]
	var bay := {}
	for b in bays(design):
		if b.uid == bay_uid:
			bay = b
	var f := fit(design, hold, cargo_id, bay)
	var n := mini(units, int(f.units))
	if n <= 0:
		return 0
	for it in hold:
		if it.cargo == cargo_id and int(it.mission) == mission_uid and int(it.bay) == (bay_uid if c.cat != "passenger" else -1):
			it.units = int(it.units) + n
			return n
	hold.append({"cargo": cargo_id, "units": n, "mission": mission_uid, "bay": bay_uid if c.cat != "passenger" else -1,
		"time_left": time_limit, "age": 0.0, "damaged": false, "comfort": 100.0, "paid": 0})
	return n


## Distribute `units` over all bays (largest free space first). Returns units loaded.
static func auto_load(design: AircraftDesign, hold: Array, cargo_id: String, units: int, mission_uid: int, time_limit := 0.0) -> int:
	var left := units
	if DB.cargo[cargo_id].cat == "passenger":
		return load_cargo(design, hold, cargo_id, units, mission_uid, -1, time_limit)
	var bs := bays(design)
	bs.sort_custom(func(a, b): return float(a.vol) > float(b.vol))
	for b in bs:
		if left <= 0:
			break
		left -= load_cargo(design, hold, cargo_id, left, mission_uid, b.uid, time_limit)
	return units - left


static func unload(hold: Array, index: int, units: int) -> void:
	var it: Dictionary = hold[index]
	it.units = int(it.units) - units
	if int(it.units) <= 0:
		hold.remove_at(index)


## Mass points for stats and physics: [{kg, pos}]
static func mass_points(design: AircraftDesign, hold: Array) -> Array:
	var bpos := {}
	for b in bays(design):
		bpos[b.uid] = b.pos
	var seat_pos: Vector3 = seats(design).pos
	var out: Array = []
	for it in hold:
		var c: Dictionary = DB.cargo[it.cargo]
		var pos: Vector3 = seat_pos if int(it.bay) < 0 else bpos.get(int(it.bay), Vector3.ZERO)
		out.append({"kg": float(c.kg) * int(it.units), "pos": pos})
	return out


static func total_kg(hold: Array) -> float:
	var kg := 0.0
	for it in hold:
		kg += float(DB.cargo[it.cargo].kg) * int(it.units)
	return kg


## Remove cargo whose bay no longer exists (part removed in hangar or broken off).
static func validate(design: AircraftDesign, hold: Array) -> Array:
	var ok := {}
	for b in bays(design):
		ok[b.uid] = true
	var lost: Array = []
	var seat_n := int(seats(design).count)
	for i in range(hold.size() - 1, -1, -1):
		var it: Dictionary = hold[i]
		if int(it.bay) < 0:
			if seat_n <= 0:
				lost.append(it)
				hold.remove_at(i)
		elif not ok.has(int(it.bay)):
			lost.append(it)
			hold.remove_at(i)
	return lost
