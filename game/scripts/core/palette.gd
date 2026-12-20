class_name Pal
## Warm pastel palette used by every generated mesh and the UI.

const TURQUOISE := Color("7fcfc9")
const TURQUOISE_DARK := Color("4f9f9c")
const SAND := Color("e9d3a6")
const SAND_LIGHT := Color("f5e8c8")
const CORAL := Color("f08a6c")
const CORAL_DARK := Color("c9644a")
const MOSS := Color("7aa35a")
const MOSS_DARK := Color("557a3e")
const CREAM := Color("fff8ec")
const INK := Color("2f4550")
const SLATE := Color("5d7480")
const STONE := Color("9a9187")
const SNOW := Color("f4f7fa")
const ICE := Color("c8e3ea")
const LAVA := Color("4a3b3b")
const EMBER := Color("ff9a3c")
const WOOD := Color("b5855a")
const WOOD_DARK := Color("8a6240")
const GLASS := Color("9fd8e8")
const METAL := Color("b9c3c8")
const DARK_METAL := Color("6c7880")
const WATER_DEEP := Color("3f8fa0")
const WATER_SHALLOW := Color("7fd3cb")
const GOOD := Color("3aa0d8")     # colour-blind friendly "ok" (blue)
const WARN := Color("f2b134")     # amber
const BAD := Color("d9534f")      # red-ish, always paired with text/icon

## Paint palette offered in the hangar.
const PAINT := [
	Color("f08a6c"), Color("e9d3a6"), Color("7fcfc9"), Color("7aa35a"), Color("fff8ec"),
	Color("2f4550"), Color("f2c14e"), Color("9b7fd1"), Color("5b9bd5"), Color("c9644a"),
	Color("b9c3c8"), Color("b5855a"),
]

## Colour for a material tier (default part tint).
static func tier_color(mat: String) -> Color:
	match mat:
		"wood": return WOOD
		"alu": return METAL
		"composite": return CREAM
		"exp": return Color("9b7fd1")
	return SAND
