class_name Paint
extends RefCounted
## The colours players can choose, and how a decal drawn in its own three colours is
## carried over to theirs: every shade keeps its part, lighter or darker as it was.

## [colour, name]. Others send these colours, so only add to the list.
const PALETTE := [
	["f4f7fa", "WHITE"], ["b4bec9", "SILVER"], ["747e8b", "GREY"], ["3c414c", "CHARCOAL"], ["202329", "BLACK"],
	["ff7a78", "CORAL"], ["d9202e", "RED"], ["861a26", "WINE"],
	["ffb27a", "PEACH"], ["ff781f", "ORANGE"], ["a4491a", "RUST"],
	["dcc190", "SAND"], ["8a5a36", "BROWN"],
	["ffe58a", "CREAM"], ["ffc21f", "YELLOW"], ["a87a16", "GOLD"],
	["b8e080", "LIME"], ["5fae3c", "GREEN"], ["2f5a2c", "FOREST"],
	["8ff0cc", "MINT"], ["22b58a", "EMERALD"], ["17594c", "PINE"],
	["a4ecff", "ICE"], ["27c3ea", "CYAN"], ["1c6580", "TEAL"],
	["9cbcff", "SKY"], ["2f62e0", "BLUE"], ["24387a", "NAVY"],
	["c9a8ff", "LILAC"], ["7a45e0", "PURPLE"], ["42297e", "INDIGO"],
	["ffb4dc", "ROSE"], ["ff3da5", "PINK"], ["98235f", "BERRY"],
]
const NONE := ["", "", ""] ## the decal's own colours


## Three colours as sent or saved, made safe. "" is the decal's own.
static func check(v: Variant) -> Array:
	var out := NONE.duplicate()
	if v is Array and v.size() == 3:
		for i in 3:
			if v[i] is String and place(v[i]) >= 0:
				out[i] = v[i]
	return out


static func place(hex: String) -> int:
	for i in PALETTE.size():
		if PALETTE[i][0] == hex:
			return i
	return -1


## Oklab, in which equal steps look equal: (lightness, green to red, blue to yellow).
static func _lab(c: Color) -> Vector3:
	var l := c.srgb_to_linear()
	var a := pow(0.4122 * l.r + 0.5363 * l.g + 0.0515 * l.b, 1.0 / 3.0)
	var b := pow(0.2119 * l.r + 0.6807 * l.g + 0.1074 * l.b, 1.0 / 3.0)
	var d := pow(0.0883 * l.r + 0.2817 * l.g + 0.6300 * l.b, 1.0 / 3.0)
	return Vector3(0.2105 * a + 0.7936 * b - 0.0041 * d, 1.9780 * a - 2.4286 * b + 0.4506 * d, 0.0259 * a + 0.7828 * b - 0.8087 * d)


static func _color(v: Vector3) -> Color:
	var a := pow(maxf(v.x + 0.3963 * v.y + 0.2158 * v.z, 0.0), 3.0)
	var b := pow(maxf(v.x - 0.1056 * v.y - 0.0639 * v.z, 0.0), 3.0)
	var d := pow(maxf(v.x - 0.0895 * v.y - 1.2915 * v.z, 0.0), 3.0)
	return Color(4.0767 * a - 3.3077 * b + 0.2310 * d, -1.2684 * a + 2.6098 * b - 0.3413 * d, -0.0042 * a - 0.7034 * b + 1.7076 * d).clamp().linear_to_srgb()


## Turns a colour of the decal into the player's: `own` and `chosen` are three each.
static func carry(color: Color, own: Array, chosen: Array) -> Color:
	var c := _lab(color)
	var near := INF
	var pair := Vector2i.ZERO
	var share := 0.0
	var labs := own.map(_lab)
	for i in 3:
		for j in range(i, 3):
			var way: Vector3 = labs[j] - labs[i]
			var t := clampf((c - labs[i]).dot(way) / maxf(way.length_squared(), 1e-6), 0.0, 1.0) if i != j else 0.0
			var far := c.distance_to(labs[i] + way * t) + (0.0 if i == j else 0.03)
			if far < near:
				near = far
				pair = Vector2i(i, j)
				share = t
	# Eyes and teeth stay black and white
	if near > 0.16 and Vector2(c.y, c.z).length() < 0.04 and (c.x < 0.35 or c.x > 0.93):
		return color
	if chosen[pair.x] == own[pair.x] and chosen[pair.y] == own[pair.y]:
		return color
	var new := _lab(chosen[pair.x]).lerp(_lab(chosen[pair.y]), share)
	var lighter: float = c.x - labs[pair.x].lerp(labs[pair.y], share).x
	var light := new.x + lighter
	if light < 0.16 or light > 1.0: # no room left, so go the other way
		light = clampf(new.x - lighter, 0.16, 1.0)
	var fade := clampf(light / maxf(new.x, 0.01), 0.0, 1.0)
	return Color(_color(Vector3(light, new.y * fade, new.z * fade)), color.a)


## Dark glass with a hint of a colour.
static func tinted(color: Color) -> Color:
	var c := _lab(color)
	var way := Vector2(c.y, c.z).limit_length(0.07)
	return _color(Vector3(0.36, way.x, way.y))


## Colours for a number and its edge on a ship: the third colour if it stands out from
## the first, or else the second, white or black.
static func readable(chosen: Array) -> Array:
	var under := _lab(chosen[0]).x
	var white := Color("f4f7fa")
	var black := Color("202329")
	for ink: Color in [chosen[2], chosen[1], white, black]:
		var light := _lab(ink).x
		if absf(light - under) > 0.28:
			return [ink, black if light > 0.6 else white]
	return [white, black]
