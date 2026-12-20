class_name Economy
## Prices: fuel, repairs, salvage, trade. Static helpers working on GameState.

const SALVAGE_BASE := 120
const SALVAGE_FACTOR := 0.15
const REPAIR_FACTOR := 0.5


static func fuel_price(airport_id: String) -> float:
	return float(DB.airport(airport_id).get("fuel_price", 1.6))


static func refuel_cost(airport_id: String, litres: float) -> int:
	return int(ceil(litres * fuel_price(airport_id)))


## Buys as much fuel as money allows up to `litres`. Returns litres bought.
static func buy_fuel(airport_id: String, litres: float) -> float:
	var cap := GameState.fuel_capacity()
	litres = minf(litres, cap - GameState.fuel)
	if litres <= 0.0:
		return 0.0
	if not GameState.is_creative():
		var affordable := float(GameState.money) / fuel_price(airport_id)
		litres = minf(litres, affordable)
	GameState.spend(refuel_cost(airport_id, litres))
	GameState.fuel += litres
	# Batteries are charged together with refuelling (electricity is cheap).
	var bcap := GameState.battery_capacity()
	if GameState.battery < bcap:
		var kwh := bcap - GameState.battery
		var c := int(ceil(kwh * 0.6))
		if GameState.spend(c):
			GameState.battery = bcap
	return litres


static func charge_cost() -> int:
	return int(ceil((GameState.battery_capacity() - GameState.battery) * 0.6))


static func repair_cost() -> int:
	var c := 0
	for p in GameState.lost_parts:
		c += int(PartGeo.price(p) * REPAIR_FACTOR)
	return c


static func salvage_cost(design: AircraftDesign) -> int:
	return SALVAGE_BASE + int(design.total_price() * SALVAGE_FACTOR)


## Trade price of a good at an airport for the current day.
static func trade_price(airport_id: String, good: String, selling: bool) -> int:
	var c: Dictionary = DB.cargo.get(good, {})
	if c.is_empty():
		return 0
	var goods: Dictionary = DB.airport(airport_id).get("goods", {})
	var f := float(goods.get(good, 1.0))
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(airport_id + good + str(GameState.day))
	f *= rng.randf_range(0.92, 1.08)
	var price := float(c.value) * f
	if selling:
		price *= 0.95
	return maxi(1, int(round(price)))


## Goods offered for sale at an airport (cheap ones).
static func goods_for_sale(airport_id: String) -> Array:
	var out: Array = []
	var goods: Dictionary = DB.airport(airport_id).get("goods", {})
	for g in goods:
		if float(goods[g]) < 1.0:
			out.append(g)
	return out


static func format_money(v: int) -> String:
	var s := str(absi(v))
	var out := ""
	while s.length() > 3:
		out = "." + s.substr(s.length() - 3) + out
		s = s.substr(0, s.length() - 3)
	return ("-" if v < 0 else "") + s + out + " T"
