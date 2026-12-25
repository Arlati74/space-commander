class_name Liveries
extends RefCounted
## The shapes painted on each ship, one function per skin. Places are in ship space:
## x is out to the side, z is back, y is up. See Livery for what the brushes do.

const BODY := ["body", "spine"]
const WING := ["wing", "strip"]
const ROUND := ["body", "spine", "trim", "pod"]

## Where a number goes: view, faces, zones, middle, height.
const NUMBERS := {
	"skua": [[Livery.TOP, Vector2(4.75, 0.62), 1.35, WING], [Livery.SIDE, Vector2(-2.6, -0.05), 0.72, BODY], [Livery.SIDE, Vector2(4.9, 1.62), 0.78, ["tail"]]],
	"kestrel": [[Livery.TOP, Vector2(5.35, 2.7), 1.9, WING], [Livery.SIDE, Vector2(-5.0, -0.1), 0.95, BODY], [Livery.SIDE, Vector2(5.9, 2.3), 1.15, ["tail"]]],
	"condor": [[Livery.TOP, Vector2(8.0, 1.4), 2.3, WING], [Livery.SIDE, Vector2(-5.4, 0.3), 1.35, BODY], [Livery.SIDE, Vector2(7.0, 3.15), 1.1, ["tail"]]],
}


static func make(ship: String, skin: Dictionary) -> Livery:
	var l := Livery.new()
	l.covered = skin.get("covered", [])
	var brush := "%s_%s" % [ship, skin.get("paint", skin.id)]
	if skin.id.begins_with("rival"):
		brush = "rival"
	match brush:
		"skua_arctic", "kestrel_arctic", "condor_arctic": _arctic(l, ship)
		"skua_night": _night(l)
		"skua_wasp": _wasp(l)
		"skua_glacier": _glacier(l)
		"skua_ember": _ember(l)
		"skua_neon": _neon(l)
		"skua_koi": _koi(l)
		"skua_checkmate": _checkmate(l)
		"kestrel_desert": _splinter(l, 11, [Color("a87f50"), Color("6e5238")], Color("f3dfb4"))
		"kestrel_jungle": _jungle(l)
		"kestrel_tiger": _tiger(l)
		"kestrel_aurora": _aurora(l)
		"kestrel_ace": _baron(l)
		"kestrel_shark": _shark(l)
		"kestrel_raptor": _raptor(l)
		"condor_gunmetal": _gunmetal(l)
		"condor_tundra": _splinter(l, 5, [Color("a9b8c8"), Color("5f7388")], Color("ffffff"))
		"condor_magma": _magma(l)
		"condor_royal": _royal(l, skin.get("shown", 0) == 0)
		"condor_orca": _orca(l)
		"condor_dragon": _dragon(l)
		"condor_starliner": _starliner(l)
		"skua_gridrunner": _gridrunner(l)
		"skua_phoenix": _phoenix(l)
		"kestrel_thunderhead": _thunderhead(l)
		"kestrel_galaxy": _galaxy(l)
		"condor_leviathan": _leviathan(l)
		"condor_prism": _prism(l)
		"rival": _rival(l, ship)
	if skin.has("own"):
		var done := {}
		for m in l.marks:
			if not done.has(m.color):
				done[m.color] = Paint.carry(m.color, skin.own, skin.swatch)
			m.color = done[m.color]
	if skin.get("shown", 0) > 0:
		_number(l, ship, skin.shown, skin.number[0], skin.number[1])
	return l


static func _number(l: Livery, ship: String, value: int, ink: Color, edge: Color) -> void:
	l.lit = false
	for place: Array in NUMBERS[ship]:
		var at: Vector2 = place[1]
		for side: float in [1.0, -1.0]:
			if place[0] == Livery.TOP:
				# On top of both wings, and the right way round underneath too
				l.on(place[3], Livery.TOP, Livery.PLUS)
				l.number(value, Vector2(at.x * side, at.y), place[2], Vector2.RIGHT, Vector2.UP, ink, edge)
				l.on(place[3], Livery.TOP, Livery.MINUS)
				l.number(value, Vector2(at.x * side, at.y), place[2], Vector2.LEFT, Vector2.UP, ink, edge)
			else:
				l.on(place[3], Livery.SIDE, Livery.PLUS if side > 0.0 else Livery.MINUS)
				l.number(value, at, place[2], Vector2(-side, 0), Vector2(0, 1), ink, edge)


# Any ship -------------------------------------------------------------------------------

static func _arctic(l: Livery, ship: String) -> void:
	var navy := Color("23365c")
	var orange := ShipModel.ORANGE
	var pale := Color("b9cbdc")
	match ship:
		"skua":
			l.on(["body"], Livery.SIDE)
			l.hoop(-4.05, -3.93, navy)
			l.shape(PackedVector2Array([Vector2(-9.1, -0.35), Vector2(-9.1, -0.02), Vector2(-4.6, 0.12), Vector2(-4.6, -0.16)]), navy)
			l.on(["pod"], Livery.TOP)
			l.hoop(2.0, 2.12, navy)
			l.hoop(4.6, 5.4, pale)
			l.on(["wing"], Livery.TOP)
			l.shape(PackedVector2Array([Vector2(3.0, 3.3), Vector2(6.5, -1.15), Vector2(6.5, 0.0), Vector2(3.0, 4.6)]), navy)
			l.shape(PackedVector2Array([Vector2(3.0, 3.0), Vector2(6.5, -1.45), Vector2(6.5, -1.32), Vector2(3.0, 3.13)]), orange)
			l.on(["tail"], Livery.SIDE)
			l.shape(PackedVector2Array([Vector2(0, 1.15), Vector2(9, 1.15), Vector2(9, 0), Vector2(0, 0)]), navy)
			l.rect(Vector2(0, 1.28), Vector2(9, 1.38), orange)
		"kestrel":
			l.on(["body"], Livery.SIDE)
			l.hoop(-7.55, -7.4, navy)
			l.shape(PackedVector2Array([Vector2(-7.4, -0.32), Vector2(-7.4, -0.12), Vector2(7.2, 0.62), Vector2(7.2, 0.12)]), navy)
			l.on(["wing"], Livery.TOP)
			l.shape(PackedVector2Array([Vector2(4.2, 4.55), Vector2(9.5, 5.4), Vector2(9.5, 7), Vector2(4.2, 7)]), navy)
			l.shape(PackedVector2Array([Vector2(4.2, 4.2), Vector2(9.5, 5.05), Vector2(9.5, 5.2), Vector2(4.2, 4.35)]), orange)
			l.shape(PackedVector2Array([Vector2(2, -4), Vector2(3.4, -2.6), Vector2(3.4, 7), Vector2(2, 7)]), pale)
			l.on(["tail"], Livery.SIDE)
			l.shape(PackedVector2Array([Vector2(2, 1.75), Vector2(9, 1.75), Vector2(9, 0), Vector2(2, 0)]), navy)
			l.rect(Vector2(2, 1.88), Vector2(9, 1.98), orange)
		"condor":
			l.on(["body"], Livery.SIDE)
			l.hoop(-9.4, -9.2, navy)
			l.hoop(-0.2, -0.02, navy)
			l.shape(PackedVector2Array([Vector2(-9.2, -0.62), Vector2(-9.2, -0.42), Vector2(-1.4, 0.0), Vector2(-1.4, -0.62)]), navy)
			l.on(["pod"], Livery.TOP)
			l.hoop(4.6, 4.75, navy)
			l.hoop(7.6, 8.6, pale)
			l.on(["wing"], Livery.TOP)
			l.shape(PackedVector2Array([Vector2(2, -4.7), Vector2(10, -1.7), Vector2(10, -0.9), Vector2(2, -3.9)]), navy)
			l.shape(PackedVector2Array([Vector2(2, -3.7), Vector2(10, -0.7), Vector2(10, -0.5), Vector2(2, -3.5)]), orange)
			l.on(["tail"], Livery.SIDE)
			l.shape(PackedVector2Array([Vector2(2, 2.75), Vector2(10, 2.75), Vector2(10, 0), Vector2(2, 0)]), navy)


static func _rival(l: Livery, ship: String) -> void:
	var size: float = {"skua": 1.0, "kestrel": 1.25, "condor": 1.6}[ship]
	var red := Color("e6293d")
	var dark := Color("22232b")
	var nose: float = {"skua": -9.0, "kestrel": -10.4, "condor": -12.4}[ship]
	l.on(["body"], Livery.TOP)
	l.hoop(nose - 1, nose + 2.0 * size, red, -0.6)
	l.hoop(nose + 2.2 * size, nose + 2.5 * size, red, -0.6)
	for i in 3: # claw marks down the flanks
		var z := 0.6 * size + i * 0.8 * size
		l.on(["body", "pod"], Livery.SIDE)
		l.lick(Vector2(z + 1.2 * size, 1.4 * size), Vector2(z, 0.5 * size), Vector2(z - 0.5 * size, -1.3 * size), 0.42 * size, red, true)
	l.on(WING, Livery.TOP)
	var tip: float = {"skua": 6.4, "kestrel": 8.5, "condor": 9.8}[ship]
	var at: float = {"skua": 1.7, "kestrel": 0.4, "condor": -1.0}[ship]
	for i in 3:
		var x := tip - (0.2 + i * 0.95) * size
		l.shape(PackedVector2Array([Vector2(x, -9), Vector2(x - 0.55 * size, -9), Vector2(x - 1.0 * size, 9), Vector2(x - 0.75 * size, 9)]), red if i == 0 else dark)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(at, 0), Vector2(12, 0), Vector2(12, 1.6 * size + 0.3), Vector2(at, 1.0 * size + 0.3)]), red)
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(tip, -9), Vector2(20, -9), Vector2(20, 9), Vector2(tip, 9)]), red)


## Angular camouflage in long leaning patches, with a pale edge here and there.
static func _splinter(l: Livery, noise_seed: int, tones: Array, light: Color) -> void:
	for view in 2:
		l.on([], view, Livery.FLAT)
		var area := Rect2(0, -13, 12, 24) if view == Livery.TOP else Rect2(-13, -3, 24, 8)
		var size := Vector2(1.9, 2.7) if view == Livery.TOP else Vector2(2.5, 1.7)
		var last := [0]
		l.patches(area, size, noise_seed + view, func(at: Vector2, n: int) -> Variant:
			var roll := absi(hash(Vector2i((at * 9.0).round()) + Vector2i(noise_seed, n))) % 10
			last[0] = roll
			return tones[0] if roll < 4 else tones[1] if roll < 7 else light if roll == 7 else null)


# Skua -------------------------------------------------------------------------------------

static func _night(l: Livery) -> void:
	var deep := Color("334273")
	var mid := Color("7189c4")
	var cyan := Color("27d3ea")
	# Big facets like a stealth plane
	for z in [-8.0, -5.6, -2.2, 1.0, 3.6]:
		l.on(BODY, Livery.TOP)
		l.shape(PackedVector2Array([Vector2(0, z), Vector2(1.2, z + 1.3), Vector2(1.2, z + 2.3), Vector2(0, z + 1.0)]), deep)
	l.on(["pod"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(1.5, 1.2), Vector2(3.5, -0.8), Vector2(3.5, 1.4), Vector2(1.5, 3.4)]), deep)
	l.shape(PackedVector2Array([Vector2(1.5, 3.9), Vector2(3.5, 1.9), Vector2(3.5, 2.5), Vector2(1.5, 4.5)]), mid)
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(3, 0.8), Vector2(5.2, -1.3), Vector2(4.2, 1.2), Vector2(3, 2.6)]), deep)
	l.shape(PackedVector2Array([Vector2(5.2, -1.3), Vector2(7.2, -3.4), Vector2(7.2, -1.9), Vector2(4.7, 0.0)]), mid)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 0.5), Vector2(8, 0.5), Vector2(8, 1.0), Vector2(4, 2.0)]), deep)
	# Thin lights
	l.lit = true
	l.on(["wing"], Livery.TOP)
	l.stroke([Vector2(3.0, 3.9), Vector2(4.6, 2.05), Vector2(5.2, 0.55), Vector2(7.2, -1.35)], [0.09], cyan)
	l.on(["body"], Livery.SIDE)
	l.stroke([Vector2(-8.4, -0.12), Vector2(-5.0, 0.02), Vector2(-4.4, 0.3), Vector2(-1.8, 0.34), Vector2(-1.2, 0.08), Vector2(3.4, 0.1)], [0.07], cyan)
	l.on(["pod"], Livery.TOP)
	l.hoop(4.85, 4.95, cyan)
	l.on(["tail"], Livery.SIDE)
	l.stroke([Vector2(3.6, 1.0), Vector2(5.0, 2.35), Vector2(8, 2.35)], [0.08], cyan)


static func _wasp(l: Livery) -> void:
	var black := Color("2b2930")
	var amber := Color("ff8a1a")
	l.on(["body"], Livery.TOP)
	l.hoop(-10, -7.5, black, 0.8)
	l.hoop(-7.2, -6.85, black, 0.8)
	for i in 4: # rings that get narrower to the tail
		l.hoop(-0.2 + i * 1.55, 0.75 + i * 1.5 - i * 0.1, black, 0.55)
	l.on(["pod"], Livery.TOP)
	for i in 3:
		l.shape(PackedVector2Array([Vector2(2.5, -0.1 + i * 1.8), Vector2(5, 1.4 + i * 1.8), Vector2(5, 2.3 + i * 1.8), Vector2(2.5, 0.8 + i * 1.8)]), black)
		l.shape(PackedVector2Array([Vector2(2.5, -0.1 + i * 1.8), Vector2(0, 1.4 + i * 1.8), Vector2(0, 2.3 + i * 1.8), Vector2(2.5, 0.8 + i * 1.8)]), black)
	# Honeycomb running out along the wings
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(5.1, -9), Vector2(8, -9), Vector2(8, 9), Vector2(5.1, 9)]), black)
	l.patches(Rect2(2.8, -3.4, 4.4, 8), Vector2(0.72, 0.62), 3, func(at: Vector2, _n: int) -> Variant:
		return null if at.x < 4.2 else amber if at.x > 6.3 else Color("ffc21f"), 0.09 / 0.7, 0.0, true)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 1.9), Vector2(8, 1.9), Vector2(8, 4), Vector2(2, 4)]), black)
	l.shape(PackedVector2Array([Vector2(2, 1.45), Vector2(8, 1.45), Vector2(8, 1.65), Vector2(2, 1.65)]), black)


static func _glacier(l: Livery) -> void:
	var tones := [Color("e4f7ff"), Color("8fd0ee"), Color("5fa9d8"), Color("3d82b8"), Color("b4e2f6")]
	for view in 2:
		l.on([], view, Livery.FLAT)
		var area := Rect2(0, -9.5, 7.5, 17) if view == Livery.TOP else Rect2(-9.5, -2, 17, 5.2)
		var size := Vector2(1.0, 1.9) if view == Livery.TOP else Vector2(1.8, 0.9)
		l.patches(area, size, 21 + view, func(at: Vector2, n: int) -> Variant:
			var back := (at.y if view == Livery.TOP else at.x) / 15.0 + 0.55 # deeper blue to the tail
			var shade := back * 3.2 + float(absi(hash(n * 7 + view)) % 100) / 60.0 - 0.9
			return tones[clampi(roundi(shade), 0, 3)] if shade < 3.4 else tones[4])
	l.on(["body"], Livery.TOP) # a clean white nose with a broken edge
	for i in 4:
		l.shape(PackedVector2Array([Vector2(i * 0.3, -10), Vector2(i * 0.3 + 0.3, -10), Vector2(i * 0.3 + 0.3, -6.6 - (i % 2) * 1.1 + i * 0.25), Vector2(i * 0.3, -7.6 + (i % 2) * 1.2 + i * 0.2)]), Color("f7fdff"))
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(3, 0.7), Vector2(7.1, -3.2), Vector2(7.1, -2.75), Vector2(3, 1.15)]), Color("f7fdff"))


static func _ember(l: Livery) -> void:
	var layers := [[Color("b8281a"), 1.0], [Color("f4601f"), 0.68], [Color("ffc63e"), 0.34]]
	for layer: Array in layers:
		var c: Color = layer[0]
		var s: float = layer[1]
		# The nose burns, and a few long flames lick back along the body
		l.on(["body"], Livery.TOP)
		l.hoop(-10, -8.6 + 2.2 * s, c)
		for f: Array in [[0.0, 2.6, 0.5], [0.5, 5.6, 0.5]]:
			l.on(["body"], Livery.TOP, Livery.FLAT)
			l.lick(Vector2(f[0], -8.8 + 2.2 * s), Vector2(f[0] + 0.5, -6.6 + f[1] * 0.3 * s), Vector2(f[0] + 0.1, -7.0 + f[1] * s), f[2] * (0.4 + 0.6 * s), c)
		for f: Array in [[-0.42, 3.4, 0.42], [0.0, 7.4, 0.46], [0.38, 4.6, 0.36]]:
			l.on(["body"], Livery.SIDE, Livery.FLAT)
			l.lick(Vector2(-8.8 + 2.2 * s, f[0] * 0.8), Vector2(-6.2 + f[1] * 0.3 * s, f[0] - 0.12), Vector2(-7.0 + f[1] * s, f[0] + 0.34), f[2] * (0.4 + 0.6 * s), c)
		# From the front edge of the wings and engines
		l.on(["pod"], Livery.TOP)
		l.hoop(-1, -0.7 + 1.0 * s, c)
		for i in 4:
			l.lick(Vector2(1.75 + i * 0.5, -0.8 + 0.95 * s), Vector2(2.1 + i * 0.5, 0.6 * s + 0.4), Vector2(1.8 + i * 0.5, (3.0 + (i % 2) * 1.6) * s), 0.52 * (0.4 + 0.6 * s), c)
		l.on(["wing"], Livery.TOP)
		l.shape(PackedVector2Array([Vector2(3, 0.6), Vector2(7.2, -3.5), Vector2(7.2, -3.5 + 1.1 * s), Vector2(3, 0.6 + 1.1 * s)]), c)
		for i in 5:
			var x := 3.3 + i * 0.82
			var z := 0.55 - (x - 3.1) * 0.97
			l.lick(Vector2(x, z + 0.9 * s), Vector2(x + 0.4, z + 1.5 * s), Vector2(x - 0.1, z + (2.6 + (i % 2) * 0.7) * s), 0.62 * (0.4 + 0.6 * s), c)
		l.on(["tail"], Livery.SIDE)
		for i in 3:
			l.lick(Vector2(3.0 + i * 0.75, 0.9 + i * 0.7 - 0.2), Vector2(4.4 + i * 0.75, 1.3 + i * 0.7), Vector2(3.6 + i * 0.8 + 2.4 * s, 0.9 + i * 0.7), 0.6 * s, c)


static func _neon(l: Livery) -> void:
	var pink := Color("ff3da5")
	var cyan := Color("38e0f0")
	var night := Color("2c1a5e")
	var violet := Color("7a3fd0")
	l.on(["body"], Livery.TOP)
	l.hoop(1.6, 9, night, -0.5)
	l.hoop(0.7, 1.2, violet, -0.5)
	l.hoop(-0.1, 0.2, violet, -0.5)
	l.on(["pod"], Livery.TOP)
	l.hoop(2.6, 9, night)
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(3, 0.6), Vector2(7.2, -3.5), Vector2(7.2, -2.0), Vector2(3, 2.4)]), violet)
	l.shape(PackedVector2Array([Vector2(3, 3.0), Vector2(7.2, -1.4), Vector2(7.2, 1), Vector2(3, 5)]), night)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 0), Vector2(9, 0), Vector2(9, 1.7), Vector2(2, 1.7)]), night)
	l.lit = true
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(3, 2.35), Vector2(7.2, -2.05), Vector2(7.2, -1.9), Vector2(3, 2.5)]), pink)
	l.shape(PackedVector2Array([Vector2(3, 2.88), Vector2(7.2, -1.52), Vector2(7.2, -1.43), Vector2(3, 2.97)]), cyan)
	l.on(["body"], Livery.SIDE)
	l.stroke([Vector2(-9.1, -0.15), Vector2(-5.2, 0.0), Vector2(-4.7, 0.32), Vector2(0.4, 0.42), Vector2(1.0, 0.1), Vector2(6.1, 0.15)], [0.1], pink)
	l.stroke([Vector2(-6.4, -0.22), Vector2(-4.9, -0.18), Vector2(-4.4, 0.12), Vector2(0.2, 0.2), Vector2(0.8, -0.14), Vector2(6.1, -0.06)], [0.06], cyan)
	l.on(["pod"], Livery.TOP)
	l.hoop(2.45, 2.6, pink)
	l.hoop(2.8, 2.88, cyan)
	l.hoop(3.05, 3.1, cyan)
	l.on(["tail"], Livery.SIDE)
	l.rect(Vector2(2, 1.7), Vector2(9, 1.8), pink)
	l.rect(Vector2(2, 1.95), Vector2(9, 2.02), cyan)


static func _koi(l: Livery) -> void:
	var red := Color("f2561d")
	var deep := Color("d63a12")
	var ink := Color("2a2830")
	# Patches as a fish has them: large and rounded, on the back only
	var blot := func(at: Vector2, w: float, h: float, turn: float, color: Color) -> void:
		var out := PackedVector2Array()
		for i in 18:
			var a := TAU * i / 18
			var r := 1.0 + 0.13 * sin(a * 3.0 + at.y) + 0.08 * cos(a * 2.0 + at.x * 3.0)
			out.append(at + (Vector2(cos(a) * w, sin(a) * h) * r).rotated(turn))
		l.shape(Geometry2D.convex_hull(out).slice(1), color)
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	l.single = true
	for b: Array in [[Vector2(0.0, -7.4), 0.75, 1.5, 0.1, red], [Vector2(0.15, -5.0), 0.8, 0.7, 0.2, ink], [Vector2(0.55, -1.4), 0.95, 1.7, -0.25, red], [Vector2(-0.7, 1.9), 0.9, 1.6, 0.3, red], [Vector2(0.4, 0.9), 0.45, 0.6, 0.0, ink], [Vector2(0.4, 5.0), 0.7, 0.9, 0.0, deep]]:
		blot.call(b[0], b[1], b[2], b[3], b[4])
	l.on(["pod"], Livery.TOP, Livery.PLUS)
	for b: Array in [[Vector2(2.7, 0.6), 0.9, 1.1, 0.2, red], [Vector2(2.2, 3.8), 0.7, 1.0, -0.3, ink], [Vector2(-2.4, 2.9), 1.0, 1.5, 0.2, red], [Vector2(-2.8, 0.1), 0.6, 0.5, 0.0, ink]]:
		blot.call(b[0], b[1], b[2], b[3], b[4])
	l.on(["wing"], Livery.TOP)
	for b: Array in [[Vector2(4.4, 0.1), 0.95, 1.2, 0.5, red], [Vector2(-3.7, 1.9), 0.9, 1.3, 0.3, red], [Vector2(-5.6, -0.9), 0.9, 0.7, 0.4, ink]]:
		blot.call(b[0], b[1], b[2], b[3], b[4])
	l.single = false
	# Fins with rays
	l.shape(PackedVector2Array([Vector2(6.1, -9), Vector2(8, -9), Vector2(8, 9), Vector2(6.1, 9)]), red)
	l.shape(PackedVector2Array([Vector2(5.92, -9), Vector2(6.0, -9), Vector2(6.0, 9), Vector2(5.92, 9)]), red)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 2.0), Vector2(9, 2.0), Vector2(9, 5), Vector2(2, 5)]), red)
	for i in 4:
		l.stroke([Vector2(3.0 + i * 0.7, 0.7), Vector2(4.6 + i * 0.62, 2.8)], [0.05], deep)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.disc(Vector2(-6.4, 0.02), 0.15, ink, 12)


static func _checkmate(l: Livery) -> void:
	var black := Color("25272e")
	var red := Color("d9202e")
	l.on(["body"], Livery.TOP)
	l.hoop(-10, -6.9, red, -0.5)
	l.hoop(-6.7, -6.55, red, -0.5)
	# Racing stripes over the back
	l.on(["body"], Livery.TOP, Livery.PLUS)
	l.rect(Vector2(0.16, -6.4), Vector2(0.52, 9), red)
	l.rect(Vector2(0.62, -6.4), Vector2(0.72, 9), black)
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(6.0, -9), Vector2(9, -9), Vector2(9, 9), Vector2(6.0, 9)]), black)
	for i in 4:
		for j in 16:
			if (i + j) % 2:
				l.rect(Vector2(6.0 + i * 0.34, -4 + j * 0.34), Vector2(6.34 + i * 0.34, -3.66 + j * 0.34), Color("f3f5f6"))
	l.shape(PackedVector2Array([Vector2(3, 0.7), Vector2(6.0, -2.21), Vector2(6.0, -1.7), Vector2(3, 1.21)]), red)
	l.on(["pod"], Livery.TOP, Livery.FLAT)
	for i in 6:
		for j in 3:
			if (i + j) % 2 == 0:
				l.rect(Vector2(1.6 + i * 0.32, 4.2 + j * 0.42), Vector2(1.92 + i * 0.32, 4.62 + j * 0.42), black)
	l.on(["pod"], Livery.SIDE, Livery.FLAT)
	for i in 6:
		for j in 3:
			if (i + j) % 2 == 0:
				l.rect(Vector2(4.2 + j * 0.42, -0.96 + i * 0.32), Vector2(4.62 + j * 0.42, -0.64 + i * 0.32), black)
	l.on(["pod"], Livery.TOP)
	l.hoop(4.05, 4.2, red)
	l.hoop(-1, -0.2, red)
	l.on(["tail"], Livery.SIDE)
	for i in 14:
		for j in 4:
			if (i + j) % 2:
				l.rect(Vector2(3 + i * 0.36, 2.0 + j * 0.27), Vector2(3.36 + i * 0.36, 2.27 + j * 0.27), black)
	l.rect(Vector2(2, 1.0), Vector2(9, 1.12), red)


# Kestrel ----------------------------------------------------------------------------------

static func _jungle(l: Livery) -> void:
	_splinter(l, 34, [Color("55773f"), Color("2f4230")], Color("b7cf7c"))
	# A gunship's grin
	_jaws(l, -10.5, -6.6, -0.3, 0.72, Color("7d1c1c"), Color("f7f2de"), Color("22261d"))
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.disc(Vector2(-7.0, 0.12), 0.24, Color("f7f2de"), 14)
	l.disc(Vector2(-7.08, 0.12), 0.11, Color("22261d"), 10)


## An open mouth on the side of the nose, running back from `tip` to `corner`.
static func _jaws(l: Livery, tip: float, corner: float, y: float, height: float, mouth: Color, teeth: Color, lip: Color) -> void:
	l.on(["body"], Livery.SIDE)
	var long := corner - tip
	var upper := PackedVector2Array()
	var lower := PackedVector2Array()
	for i in 9:
		var t := i / 8.0
		var open := height * pow(1.0 - t, 0.6) * 0.5
		var middle := y + 0.3 * height * t * t
		upper.append(Vector2(tip + long * t, middle + open))
		lower.append(Vector2(tip + long * t, middle - open))
	for grow: Array in [[0.09, lip], [0.0, mouth]]:
		for i in 8:
			var g := Vector2(0, grow[0])
			l.shape(PackedVector2Array([upper[i] + g, upper[i + 1] + g, lower[i + 1] - g, lower[i] - g]), grow[1])
	var count := 8
	for i in count:
		var a := float(i) / count * 0.96
		var b := float(i + 1) / count * 0.96
		for edge: PackedVector2Array in [upper, lower]:
			var p := _along(edge, a)
			var q := _along(edge, b)
			var way := -1.0 if edge == upper else 1.0
			l.shape(PackedVector2Array([p, q, (p + q) * 0.5 + Vector2(0, way * height * 0.44 * pow(1.0 - a, 0.55))]), teeth)


static func _along(line: PackedVector2Array, t: float) -> Vector2:
	var at := t * (line.size() - 1)
	var i := mini(int(at), line.size() - 2)
	return line[i].lerp(line[i + 1], at - i)


static func _tiger(l: Livery) -> void:
	var black := Color("27211f")
	var cream := Color("fff0d6")
	l.on(["body", "trim"], Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), cream)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.shape(PackedVector2Array([Vector2(-11, -3), Vector2(-11, -0.45), Vector2(-5, -0.55), Vector2(8, -0.35), Vector2(8, -3)]), cream)
	# Stripes reach down from the back and run out to a point
	for i in 9:
		var z := -7.2 + i * 1.62
		var w := 0.42 + 0.07 * (i % 3)
		l.on(BODY, Livery.TOP, Livery.FLAT)
		l.stroke([Vector2(0, z - 0.25), Vector2(0.7, z), Vector2(2.0, z + 0.45)], [w * 0.6, w, w * 1.05], black)
		l.on(BODY, Livery.SIDE, Livery.FLAT)
		l.lick(Vector2(z + 0.3, 1.5), Vector2(z + 0.75, 0.5), Vector2(z + 0.1 + 0.5 * (i % 2), -0.5 - 0.25 * (i % 2)), w * 1.3, black)
		if i % 2:
			l.lick(Vector2(z + 0.75, -1.3), Vector2(z + 1.1, -0.7), Vector2(z + 1.3, -0.1), w * 0.8, black)
	l.on(WING, Livery.TOP)
	for i in 7: # from the front edge back, and from the back edge forward
		var x := 2.9 + i * 0.95
		var lead := -2.6 + (x - 2.4) * 1.05
		l.lick(Vector2(x, lead - 0.4), Vector2(x + 0.75, lead + 1.0), Vector2(x + 0.35, lead + 3.3 - i * 0.2), 0.52, black)
		l.lick(Vector2(x + 0.45, 6.6), Vector2(x - 0.1, 5.2), Vector2(x + 0.35, 3.6 + i * 0.25), 0.46, black)
	l.on(["tail"], Livery.SIDE)
	for i in 5:
		l.lick(Vector2(2.6 + i * 0.95, 1.2 + i * 0.62), Vector2(4.4 + i * 0.7, 1.5 + i * 0.5), Vector2(5.9 + i * 0.5, 1.2 + i * 0.55), 0.34, black)
	l.on(["body"], Livery.TOP, Livery.FLAT) # brow
	l.lick(Vector2(0.15, -6.7), Vector2(0.8, -7.4), Vector2(0.75, -8.8), 0.3, black)


static func _aurora(l: Livery) -> void:
	var ribbons := [Color("45e8ba"), Color("3fb6e6"), Color("6a6cf0"), Color("a45cf0")]
	# Curtains of light sweeping back from the nose over the wings
	l.on([], Livery.TOP, Livery.PLUS)
	for r in 4:
		var points := []
		var widths := []
		for i in 13:
			var t := i / 12.0
			points.append(Vector2(0.1 + t * (3.0 + r * 2.3) + 0.35 * sin(t * 9.0 + r * 0.8), -10.4 + r * 0.6 + t * (18.0 - r * 1.1) - r * t * 0.4))
			widths.append(0.10 + 1.25 * pow(sin(PI * minf(t * 0.75 + 0.08, 1.0)), 1.3) - 0.10 * r)
		l.stroke(points, widths, ribbons[r])
		var light := []
		for i in 13:
			light.append(points[i] + Vector2(-widths[i] * 0.38, 0.0))
		l.stroke(light, widths.map(func(w: float) -> float: return w * 0.22), ribbons[r].lerp(Color.WHITE, 0.55))
	l.on(["body", "trim"], Livery.SIDE, Livery.FLAT)
	for r in 3:
		var points := []
		var widths := []
		for i in 13:
			var t := i / 12.0
			points.append(Vector2(-10.4 + t * 19.0, -0.65 + r * 0.55 + 0.26 * sin(t * 8.0 + r)))
			widths.append(0.08 + 0.42 * sin(PI * t))
		l.stroke(points, widths, ribbons[r])
	l.on(["tail"], Livery.SIDE)
	for r in 4:
		l.stroke([Vector2(2, 1.0 + r * 0.72), Vector2(5, 1.45 + r * 0.72), Vector2(7, 1.2 + r * 0.72), Vector2(9, 1.6 + r * 0.72)], [0.5, 0.5, 0.42, 0.4], ribbons[r])
	# Stars
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	l.on([], Livery.TOP, Livery.PLUS)
	for i in 26:
		l.star(Vector2(rng.randf_range(0.2, 8.5), rng.randf_range(-8, 6.5)), rng.randf_range(0.08, 0.17), Color("eafff8"), 4, 0.35)


static func _baron(l: Livery) -> void:
	var cream := Color("f6f1e6")
	var dark := Color("2a2226")
	l.on(["body"], Livery.TOP)
	l.hoop(-11, -8.8, cream, 0.35)
	l.hoop(-8.55, -8.4, cream, 0.35)
	l.hoop(4.9, 5.7, cream)
	l.hoop(5.15, 5.45, dark)
	# Sunburst on the wings
	l.on(WING, Livery.TOP, Livery.PLUS)
	for i in 6:
		var a := deg_to_rad(4.0 + i * 13.5)
		var b := a + deg_to_rad(5.8)
		var hub := Vector2(1.3, -4.4)
		l.shape(PackedVector2Array([hub, hub + Vector2(cos(a), sin(a)) * 18.0, hub + Vector2(cos(b), sin(b)) * 18.0]), cream)
	l.on(WING, Livery.TOP)
	l.shape(PackedVector2Array([Vector2(8.3, -9), Vector2(12, -9), Vector2(12, 9), Vector2(8.3, 9)]), dark)
	l.shape(PackedVector2Array([Vector2(8.05, -9), Vector2(8.2, -9), Vector2(8.2, 9), Vector2(8.05, 9)]), cream)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.stroke([Vector2(-8.2, -0.2), Vector2(-3.5, -0.05), Vector2(-3.0, 0.45), Vector2(4.9, 0.85)], [0.1, 0.16, 0.2, 0.3], cream)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 3.15), Vector2(9, 3.15), Vector2(9, 5), Vector2(2, 5)]), dark)
	l.rect(Vector2(2, 2.9), Vector2(9, 3.05), cream)
	l.on(["spine"], Livery.TOP)
	l.rect(Vector2(0, -3), Vector2(0.16, 7), cream)


static func _shark(l: Livery) -> void:
	var pale := Color("e8eef2")
	var dark := Color("3f5870")
	l.on(["body", "trim"], Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), pale)
	l.on(WING, Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), pale)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	for i in 10: # a wavy waterline
		var z := -11.0 + i * 2.0
		l.shape(PackedVector2Array([Vector2(z, -4), Vector2(z + 2.0, -4), Vector2(z + 2.0, -0.05 + 0.12 * sin((i + 1) * 1.9)), Vector2(z, -0.05 + 0.12 * sin(i * 1.9))]), pale)
	_jaws(l, -10.5, -6.0, -0.42, 0.85, Color("c51f2b"), Color("ffffff"), Color("1f2a35"))
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.disc(Vector2(-7.2, 0.18), 0.2, Color("ffffff"), 14)
	l.disc(Vector2(-7.25, 0.17), 0.12, Color("16181f"), 12)
	for i in 4: # gills
		l.lick(Vector2(-5.2 + i * 0.36, 0.55), Vector2(-4.95 + i * 0.36, 0.1), Vector2(-5.2 + i * 0.36, -0.45), 0.14, Color("1f2a35"), true)
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	l.stroke([Vector2(0, -9), Vector2(0, -6), Vector2(0, 0), Vector2(0, 8)], [0.2, 0.7, 1.5, 0.8], dark)
	l.on(WING, Livery.TOP, Livery.PLUS)
	l.shape(PackedVector2Array([Vector2(2, -3.6), Vector2(9.6, 4.35), Vector2(9.6, 5.0), Vector2(2, -1.6)]), dark)
	l.shape(PackedVector2Array([Vector2(8.3, -9), Vector2(12, -9), Vector2(12, 9), Vector2(7.7, 9)]), dark)
	for i in 5: # light coming through the water
		var x := 3.0 + i * 1.05
		l.lick(Vector2(x, 0.4 + i * 0.7), Vector2(x + 0.5, 2.6 + i * 0.4), Vector2(x - 0.1, 5.0), 0.17, Color("86a5bf"), true)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(2, 0), Vector2(5.9, 1.0), Vector2(8, 3.4), Vector2(8, 5), Vector2(2, 5)]), dark)


static func _raptor(l: Livery) -> void:
	var cream := Color("f3e3c2")
	var brown := Color("8a5432")
	var dark := Color("4a3024")
	var gold := Color("f2b53a")
	# Rows of feathers, the longest at the back edge
	l.on(WING, Livery.TOP)
	for row in 4:
		var back := 6.9 - row * 1.75
		for i in 14:
			var x := 2.2 + i * 0.56 + 0.28 * (row % 2)
			var z := back + (x - 2.4) * (0.02 + 0.24 * row) * 1.0
			var long := 2.6
			var tone: Color = [dark, brown, Color("b9793f"), Color("e0ad6a")][row]
			var feather := PackedVector2Array([Vector2(x - 0.27, z - long), Vector2(x + 0.27, z - long), Vector2(x + 0.27, z - 0.42), Vector2(x + 0.12, z - 0.08), Vector2(x, z), Vector2(x - 0.12, z - 0.08), Vector2(x - 0.27, z - 0.42)])
			var edge := feather.duplicate()
			for p in edge.size():
				edge[p] = edge[p] + Vector2(0, 0.13)
			l.shape(edge, cream if row < 3 else dark)
			l.shape(feather, tone if i % 2 or row == 3 else tone.lerp(cream, 0.13))
	# Speckled breast, dark hood, gold beak
	l.on(["body", "trim"], Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), cream)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.shape(PackedVector2Array([Vector2(-11, -4), Vector2(9, -4), Vector2(9, -0.1), Vector2(-5.5, 0.25), Vector2(-11, -0.3)]), cream)
	for i in 14:
		for j in 3:
			var z := -4.6 + i * 0.85 + 0.42 * (j % 2)
			l.shape(PackedVector2Array([Vector2(z, -0.12 - j * 0.34), Vector2(z + 0.12, -0.3 - j * 0.34), Vector2(z, -0.4 - j * 0.34), Vector2(z - 0.12, -0.3 - j * 0.34)]), brown)
	l.on(["body"], Livery.TOP)
	l.hoop(-11, -9.0, gold, 0.4)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.lick(Vector2(-8.4, 0.2), Vector2(-7.0, 0.1), Vector2(-6.4, -0.95), 0.4, dark)
	l.disc(Vector2(-7.75, 0.12), 0.21, gold, 14)
	l.disc(Vector2(-7.77, 0.12), 0.13, Color("1a1412"), 12)
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	l.stroke([Vector2(0, -8.8), Vector2(0, -6), Vector2(0, 8)], [0.4, 1.3, 1.6], dark)
	l.on(["tail"], Livery.SIDE)
	for i in 4:
		l.shape(PackedVector2Array([Vector2(0, 0.9 + i * 0.75), Vector2(10, 1.5 + i * 0.75), Vector2(10, 1.85 + i * 0.75), Vector2(0, 1.25 + i * 0.75)]), dark if i % 2 else cream)


# Condor -----------------------------------------------------------------------------------

static func _gunmetal(l: Livery) -> void:
	var black := Color("2c3038")
	var yellow := Color("ffd02e")
	var plate := Color("7d8896")
	var light := Color("b3bdc8")
	# Armour plates
	for view in 2:
		l.on(["body", "wing"], view, Livery.FLAT)
		var area := Rect2(0, -13, 10, 23) if view == Livery.TOP else Rect2(-13, -2.4, 23, 5)
		l.patches(area, Vector2(1.7, 2.3) if view == Livery.TOP else Vector2(2.6, 1.3), 8 + view, func(_at: Vector2, n: int) -> Variant:
			var roll := absi(hash(n * 31 + view)) % 6
			return plate if roll < 2 else light if roll == 2 else null, 0.05, 0.0)
	# Hazard stripes
	var hazard := func(where: Array, from: float, to: float) -> void:
		l.on(where, Livery.TOP)
		l.hoop(from, to, yellow)
		l.view = Livery.TOP
		for i in 12:
			var x := i * 0.9
			l.shape(PackedVector2Array([Vector2(x, from), Vector2(x + 0.45, from), Vector2(x + 0.45 + (to - from) * 0.6, to), Vector2(x + (to - from) * 0.6, to)]), black)
	hazard.call(["body"], -10.45, -9.6)
	hazard.call(["body"], -1.4, -0.4)
	hazard.call(["pod"], 3.6, 4.4)
	l.on(["wing"], Livery.TOP)
	l.rect(Vector2(9.8, -9), Vector2(13, 9), yellow)
	for i in 9:
		l.shape(PackedVector2Array([Vector2(9.7, -3.4 + i * 1.1), Vector2(11.6, -2.2 + i * 1.1), Vector2(11.6, -1.65 + i * 1.1), Vector2(9.7, -2.85 + i * 1.1)]), black)
	l.on(["tail"], Livery.SIDE)
	l.rect(Vector2(2, 3.8), Vector2(12, 5), black)
	l.rect(Vector2(2, 3.65), Vector2(12, 3.8), yellow)


static func _magma(l: Livery) -> void:
	var rock := [Color("33282d"), Color("2b2126"), Color("3f3236")]
	var glow := [Color("ff5a1f"), Color("ff8a2a"), Color("ffc04a")]
	for view in 2:
		var area := Rect2(0, -12.6, 11.6, 23) if view == Livery.TOP else Rect2(-12.6, -3, 23, 8)
		var size := Vector2(1.7, 2.0) if view == Livery.TOP else Vector2(2.0, 1.5)
		l.on([], view, Livery.FLAT)
		l.lit = true
		l.rect(area.position, area.end, glow[0])
		l.patches(area, size, 13 + view, func(_at: Vector2, n: int) -> Variant: return glow[n % 3] if n % 4 == 0 else null)
		l.lit = false
		# Slabs of rock float on it, closer together in some places
		l.patches(area, size, 13 + view, func(_at: Vector2, n: int) -> Variant: return rock[absi(hash(n)) % 3], 0.075)


static func _royal(l: Livery, crest: bool) -> void:
	var gold := Color("ffc84a")
	var navy := Color("2c3f80")
	var ivory := Color("f6f1e2")
	l.on(["body"], Livery.TOP)
	l.hoop(-13, -9.9, navy, -0.35)
	l.hoop(-9.9, -9.7, gold, -0.35)
	l.hoop(-9.5, -9.42, gold, -0.35)
	l.hoop(6.6, 6.8, gold)
	l.hoop(6.8, 12, navy)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.rect(Vector2(-9.1, -0.95), Vector2(6.6, -0.78), gold)
	l.shape(PackedVector2Array([Vector2(-9.1, -4), Vector2(6.6, -4), Vector2(6.6, -0.95), Vector2(-9.1, -0.95)]), navy)
	# Wings: a deep border, a fine line inside it, and a star
	l.on(["wing", "strip"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(2, -4.75), Vector2(12, -0.9), Vector2(12, 0.2), Vector2(2, -3.65)]), navy)
	l.shape(PackedVector2Array([Vector2(2, -3.65), Vector2(12, 0.2), Vector2(12, 0.42), Vector2(2, -3.43)]), gold)
	l.rect(Vector2(9.7, -9), Vector2(13, 9), navy)
	l.rect(Vector2(9.5, -9), Vector2(9.7, 9), gold)
	l.shape(PackedVector2Array([Vector2(2, 4.6), Vector2(9.5, 3.1), Vector2(9.5, 3.25), Vector2(2, 4.75)]), gold)
	if crest: # the number takes its place
		l.disc(Vector2(8.0, 1.5), 1.12, gold, 28)
		l.disc(Vector2(8.0, 1.5), 1.0, navy, 28)
		l.star(Vector2(8.0, 1.5), 0.88, ivory, 8, 0.45)
	l.on(["pod"], Livery.TOP)
	l.hoop(3.4, 3.6, gold)
	l.hoop(3.6, 4.4, ivory)
	l.hoop(4.4, 4.6, gold)
	l.on(["tail"], Livery.SIDE)
	l.rect(Vector2(2, 3.75), Vector2(12, 5), ivory)
	l.rect(Vector2(2, 3.6), Vector2(12, 3.75), gold)
	l.on(["spine"], Livery.TOP)
	l.rect(Vector2(0, -5), Vector2(0.22, 9), gold)
	l.rect(Vector2(0.38, -5), Vector2(0.46, 9), gold)


static func _orca(l: Livery) -> void:
	var white := Color("f4fafc")
	var grey := Color("8d98aa")
	l.on(["body", "trim"], Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), white)
	l.on(["wing", "strip"], Livery.TOP, Livery.MINUS)
	l.shape(PackedVector2Array([Vector2(0, -9), Vector2(8.6, -9), Vector2(7.6, 9), Vector2(0, 9)]), white)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	# White from the chin, dipping, then sweeping up the flank
	var top := [Vector2(-13, -0.35), Vector2(-10.5, -0.5), Vector2(-7, -0.95), Vector2(-3, -1.15), Vector2(0, -0.85), Vector2(2.4, 0.0), Vector2(4.2, 0.75), Vector2(5.0, 0.8), Vector2(4.9, 0.3), Vector2(6.4, -0.6), Vector2(10, -0.9)]
	for i in top.size() - 1:
		if top[i + 1].x > top[i].x:
			l.shape(PackedVector2Array([top[i], top[i + 1], Vector2(top[i + 1].x, -5), Vector2(top[i].x, -5)]), white)
	# The eye patch, above and behind where the eye would be
	var patch := PackedVector2Array()
	for i in 20:
		patch.append(Vector2(-8.0, 0.42) + (Vector2(cos(TAU * i / 20) * 1.15, sin(TAU * i / 20) * 0.36)).rotated(0.12))
	l.on(["body"], Livery.SIDE)
	l.shape(patch, white)
	# The grey saddle behind the fin, and white under the tips
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	l.stroke([Vector2(0.2, 5.6), Vector2(1.3, 4.6), Vector2(2.6, 2.6), Vector2(2.9, 1.0)], [1.5, 1.3, 0.8, 0.1], grey)
	l.on(["wing"], Livery.TOP, Livery.PLUS)
	l.lick(Vector2(2.4, 5.8), Vector2(6.5, 4.6), Vector2(11.4, 3.4), 0.7, grey)
	l.on(["pod"], Livery.TOP, Livery.PLUS)
	l.lick(Vector2(4.6, 8.8), Vector2(4.2, 6.2), Vector2(4.7, 2.6), 0.9, grey)
	l.on(["pod"], Livery.TOP, Livery.MINUS)
	l.rect(Vector2(0, -20), Vector2(20, 20), white)


static func _dragon(l: Livery) -> void:
	var greens := [Color("1f6a4c"), Color("277d58"), Color("35a06a")]
	var gold := Color("e8b23c")
	var dark := Color("133b2d")
	# Scales, each over the one behind it
	var scales := func(where: Array, from: float, to: float, wide: float, x0: float, x1: float, size: float) -> void:
		l.on(where, Livery.TOP, Livery.FLAT)
		var rows := int((to - from) / (size * 0.62))
		for r in rows:
			var z := to - r * size * 0.62
			for i in ceili((x1 - x0) / wide) + 1:
				var x := x0 + i * wide + (wide * 0.5 if r % 2 else 0.0)
				for grow: Array in [[0.0, dark], [0.12 * size, greens[absi(hash(Vector2i(i, r))) % 3]]]:
					var g: float = grow[0]
					var w := wide * 0.5 - g * 0.35
					l.shape(PackedVector2Array([Vector2(x - w, z - size), Vector2(x + w, z - size), Vector2(x + w, z - size * 0.42 - g), Vector2(x + w * 0.55, z - size * 0.12 - g), Vector2(x, z - g), Vector2(x - w * 0.55, z - size * 0.12 - g), Vector2(x - w, z - size * 0.42 - g)]), grow[1])
	scales.call(["body"], -9.0, 9.6, 1.16, 0.0, 2.8, 1.6)
	scales.call(["pod"], 1.0, 9.0, 1.1, 3.5, 5.9, 1.5)
	# Webbed wings: gold bones with dark skin between
	l.on(["wing", "strip"], Livery.TOP)
	var hub := Vector2(2.2, -4.6)
	l.rect(Vector2(0, -9), Vector2(14, 9), Color("184f3c"))
	for i in 5:
		var end := Vector2(12.4 - i * 2.35, 0.9 + i * 1.5)
		var next := Vector2(12.4 - (i + 1) * 2.35, 0.9 + (i + 1) * 1.5)
		l.shape(PackedVector2Array([hub, hub.lerp(end, 0.86), hub.lerp((end + next) * 0.5, 0.74)]), greens[1])
		l.stroke([hub, hub.lerp(end, 0.6), hub.lerp(end, 1.1)], [0.34, 0.24, 0.10], gold)
	l.shape(PackedVector2Array([Vector2(2, -4.75), Vector2(12, -0.9), Vector2(12, -0.45), Vector2(2, -4.2)]), gold)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	for i in 14: # plates along the belly line
		var z := -9.4 + i * 1.35
		l.shape(PackedVector2Array([Vector2(z, -3), Vector2(z + 1.25, -3), Vector2(z + 1.25, -0.85), Vector2(z + 0.1, -0.55)]), gold)
	l.on(["body"], Livery.TOP)
	l.hoop(-13, -11.4, gold, -0.3)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.shape(PackedVector2Array([Vector2(-10.9, 0.02), Vector2(-9.7, 0.55), Vector2(-9.2, 0.3), Vector2(-9.9, 0.0)]), Color("ffe14a"))
	l.shape(PackedVector2Array([Vector2(-10.1, 0.02), Vector2(-9.95, 0.42), Vector2(-9.8, 0.05)]), Color("16181f"))
	l.on(["spine"], Livery.TOP)
	for i in 9: # spikes down the back
		var z := -4.2 + i * 1.45
		l.shape(PackedVector2Array([Vector2(0, z), Vector2(0.5, z + 1.25), Vector2(0, z + 0.95)]), gold)
	l.on(["tail"], Livery.SIDE)
	for i in 5:
		l.lick(Vector2(3.8 + i * 0.9, 2.2 + i * 0.45), Vector2(6 + i * 0.6, 2.7 + i * 0.42), Vector2(9.6, 2.6 + i * 0.45), 0.22, gold)


static func _starliner(l: Livery) -> void:
	var bands := [Color("2f8086"), Color("f2a33a"), Color("e4632a"), Color("a8322a")]
	# One set of stripes flows from the nose along the side, then up over the tail
	l.on(["body"], Livery.SIDE)
	for i in 4:
		var y := -0.55 - i * 0.27
		l.stroke([Vector2(-13, y + 0.45), Vector2(-9.6, y + 0.22), Vector2(-5.5, y + 0.1), Vector2(-1.0, y + 0.1), Vector2(2.4, y + 0.55), Vector2(5.6, y + 1.7), Vector2(9.6, y + 3.4)], [0.28], bands[i])
	l.on(["pod"], Livery.TOP)
	for i in 4:
		l.hoop(3.3 + i * 0.5, 3.8 + i * 0.5, bands[i])
	l.on(["wing", "strip"], Livery.TOP)
	for i in 4:
		var d := i * 0.62
		l.stroke([Vector2(2.0, 1.6 + d), Vector2(5.4, 1.6 + d), Vector2(7.6 + d * 0.41, 0.6 + d), Vector2(8.9 + d * 0.41, -6.0 + d)], [0.62], bands[i])
	l.on(["tail"], Livery.SIDE)
	for i in 4:
		l.shape(PackedVector2Array([Vector2(1.6 + i * 0.75, 1.0), Vector2(2.36 + i * 0.75, 1.0), Vector2(7.0 + i * 0.75, 5.0), Vector2(6.24 + i * 0.75, 5.0)]), bands[i])
	# Cabin windows
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	for i in 9:
		l.disc(Vector2(-3.4 + i * 0.62, 0.62), 0.16, Color("16323a"), 10)
	l.on(["body"], Livery.TOP)
	l.hoop(-13, -11.7, bands[0])
	l.on(["spine"], Livery.TOP)
	for i in 3:
		l.rect(Vector2(i * 0.24, -5), Vector2(0.24 + i * 0.24, 9), bands[2 - i])


# To be won ------------------------------------------------------------------------------
# These move: see shaders/living_paint.gdshaderinc for what each effect does.

static func _light(l: Livery, color: Color) -> Color:
	l.lit = true
	return Color(color, Skins.LIVE_LIGHT)


static func _paint(l: Livery, color: Color) -> Color:
	l.lit = false
	return Color(color, Skins.LIVE_PAINT)


## A circuit: a line with a round pad at its end.
static func _trace(l: Livery, points: Array, width: float, color: Color, pad := 2.2) -> void:
	l.stroke(points, [width], color)
	l.disc(points[-1], width * pad, color, 8)


static func _gridrunner(l: Livery) -> void:
	var panel := _paint(l, Color("46557f"))
	l.on(["wing"], Livery.TOP)
	l.shape(PackedVector2Array([Vector2(3.2, 1.0), Vector2(6.9, -2.6), Vector2(6.9, -1.7), Vector2(5.0, 1.0), Vector2(3.2, 2.2)]), panel)
	l.on(["pod"], Livery.TOP)
	l.hoop(1.2, 3.4, panel)
	l.on(["body"], Livery.TOP)
	l.hoop(-7.4, -5.4, panel, 0.7)
	l.hoop(1.0, 3.2, panel, -0.4)
	l.on(["tail"], Livery.SIDE)
	l.shape(PackedVector2Array([Vector2(3.4, 0.5), Vector2(8, 0.5), Vector2(8, 1.5), Vector2(4.4, 1.5)]), panel)
	var cyan := _light(l, Color("1fd6ff"))
	l.on(["wing"], Livery.TOP)
	l.stroke([Vector2(2.9, 0.75), Vector2(7.3, -3.55)], [0.2], cyan) # the front edge
	_trace(l, [Vector2(2.9, 1.7), Vector2(4.0, 1.7), Vector2(5.0, 0.7), Vector2(5.0, -0.2), Vector2(6.3, -1.5), Vector2(6.3, -1.9)], 0.09, cyan)
	_trace(l, [Vector2(2.9, 2.1), Vector2(4.25, 2.1), Vector2(5.5, 0.85), Vector2(5.5, 0.1), Vector2(6.75, -1.15)], 0.09, cyan)
	_trace(l, [Vector2(2.9, 2.5), Vector2(3.5, 2.5), Vector2(4.2, 3.2)], 0.09, cyan)
	_trace(l, [Vector2(2.9, 1.3), Vector2(3.7, 1.3), Vector2(4.4, 0.6)], 0.09, cyan)
	l.on(["pod"], Livery.TOP)
	l.hoop(1.05, 1.17, cyan)
	l.hoop(3.45, 3.6, cyan)
	_trace(l, [Vector2(2.2, 1.1), Vector2(2.2, 1.9), Vector2(2.6, 2.3), Vector2(2.6, 2.7)], 0.09, cyan)
	_trace(l, [Vector2(2.75, 3.5), Vector2(2.75, 4.4), Vector2(2.35, 4.8), Vector2(2.35, 6.0)], 0.09, cyan)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.stroke([Vector2(-9.2, -0.12), Vector2(-6.6, -0.12), Vector2(-6.2, 0.22), Vector2(-3.0, 0.3), Vector2(-2.6, 0.02), Vector2(1.6, 0.02), Vector2(2.0, 0.3), Vector2(6.2, 0.3)], [0.12], cyan)
	_trace(l, [Vector2(-7.4, -0.12), Vector2(-7.1, -0.4), Vector2(-5.2, -0.4)], 0.08, cyan)
	_trace(l, [Vector2(-2.2, 0.02), Vector2(-1.8, -0.36), Vector2(0.4, -0.36)], 0.08, cyan)
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	l.stroke([Vector2(0.45, -8.8), Vector2(0.45, -6.8), Vector2(0.75, -6.4), Vector2(0.75, 0.6), Vector2(0.4, 1.0), Vector2(0.4, 6.2)], [0.09], cyan)
	_trace(l, [Vector2(0.0, -8.3), Vector2(0.0, -6.4)], 0.09, cyan)
	l.on(["tail"], Livery.SIDE)
	_trace(l, [Vector2(3.0, 0.95), Vector2(4.6, 0.95), Vector2(5.5, 1.85), Vector2(6.4, 1.85)], 0.09, cyan)
	_trace(l, [Vector2(7.6, 0.75), Vector2(5.8, 0.75), Vector2(5.4, 1.15)], 0.09, cyan)
	l.stroke([Vector2(4.6, 2.4), Vector2(8.5, 2.4)], [0.1], cyan)


static func _phoenix(l: Livery) -> void:
	# Each feather is fire inside a dark edge
	var feather := func(root: Vector2, tip: Vector2, wide: float) -> void:
		var way := tip - root
		var side := way.orthogonal().normalized() * wide * 0.5
		for grow: Array in [[1.0, 0.0], [0.72, 0.1]]:
			var s: Vector2 = side * grow[0]
			var a: Vector2 = root + way * grow[1]
			var c := Color("3d1018") if grow[1] == 0.0 else _light(l, Color("ff5a1c"))
			if grow[1] == 0.0:
				l.lit = false
			l.shape(PackedVector2Array([a - s * 0.55, root + way * 0.55 - s, root + way * 0.82 - s * 0.72, tip - way * 0.1 * grow[1], root + way * 0.82 + s * 0.72, root + way * 0.55 + s, a + s * 0.55]), c)
	l.on(["wing"], Livery.TOP)
	for i in 5: # long flight feathers, then short ones over their roots
		var t := i / 4.0
		feather.call(Vector2(3.0 + t * 3.9, 0.9 - t * 3.9), Vector2(3.3 + t * 4.1, 4.4 - t * 4.4), 1.15)
	for i in 5:
		var t := i / 4.0
		feather.call(Vector2(3.0 + t * 4.0, 0.3 - t * 3.9), Vector2(3.15 + t * 4.1, 2.2 - t * 4.2), 1.08)
	var gold := Color("ffd65a")
	l.lit = false
	l.stroke([Vector2(2.9, 0.75), Vector2(7.3, -3.55)], [0.5], gold)
	l.on(["pod"], Livery.TOP, Livery.FLAT)
	for r in 3:
		for i in 3:
			var at := Vector2(1.9 + i * 0.7 + (0.35 if r == 1 else 0.0), 3.4 - r * 1.5)
			feather.call(at, at + Vector2(0, 2.6), 0.74)
	# The head: a gold beak, an eye, and flames for a crest
	l.lit = false
	l.on(["body"], Livery.TOP)
	l.hoop(-10, -8.2, gold, 0.9)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.shape(PackedVector2Array([Vector2(-7.7, 0.06), Vector2(-7.0, 0.32), Vector2(-6.3, 0.16), Vector2(-6.9, 0.0)]), Color("fff3c0"))
	l.shape(PackedVector2Array([Vector2(-7.05, 0.05), Vector2(-6.9, 0.27), Vector2(-6.7, 0.06)]), Color("16181f"))
	var fire := _light(l, Color("ff5a1c"))
	for i in 4:
		l.lick(Vector2(-6.0 + i * 1.9, -0.3 + (i % 2) * 0.35), Vector2(-4.4 + i * 1.9, -0.5 + (i % 2) * 0.3), Vector2(-2.6 + i * 1.9, 0.25 + (i % 2) * 0.12), 0.46, fire)
	l.on(["body", "spine"], Livery.TOP, Livery.PLUS)
	for i in 5:
		l.lick(Vector2(0.28, -7.6 + i * 2.6), Vector2(0.95, -6.4 + i * 2.6), Vector2(0.35, -4.2 + i * 2.6), 0.5, fire)
	l.on(["tail"], Livery.SIDE)
	for i in 4:
		feather.call(Vector2(3.0 + i * 0.6, 0.55 + i * 0.6), Vector2(8.2, 1.1 + i * 0.62), 0.66)


static func _thunderhead(l: Livery) -> void:
	# The paint is the storm; one great bolt runs down each wing, with branches
	var bolt := _light(l, Color("ffe14d"))
	var zigzag := func(points: Array, from: float, to: float) -> void:
		var widths := []
		for i in points.size():
			widths.append(lerpf(from, to, float(i) / (points.size() - 1)))
		l.stroke(points, widths, bolt)
	l.on(["wing", "strip"], Livery.TOP)
	zigzag.call([Vector2(1.8, -1.6), Vector2(3.3, 0.5), Vector2(3.0, 1.1), Vector2(5.2, 2.5), Vector2(4.9, 3.1), Vector2(7.0, 4.2), Vector2(6.8, 4.7), Vector2(9.6, 6.4)], 0.42, 0.06)
	zigzag.call([Vector2(3.2, 0.7), Vector2(4.8, 0.6), Vector2(4.9, 1.0), Vector2(6.6, 1.7)], 0.2, 0.03)
	zigzag.call([Vector2(5.0, 2.8), Vector2(4.5, 4.2), Vector2(4.8, 4.4), Vector2(4.3, 5.8)], 0.2, 0.03)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	zigzag.call([Vector2(-10.6, -0.1), Vector2(-7.8, 0.35), Vector2(-8.0, -0.12), Vector2(-4.6, 0.3), Vector2(-4.9, -0.3), Vector2(-1.0, 0.25), Vector2(-1.3, -0.35), Vector2(4.4, 0.1)], 0.3, 0.05)
	l.on(["tail"], Livery.SIDE)
	zigzag.call([Vector2(7.4, 4.0), Vector2(5.8, 2.5), Vector2(6.5, 2.4), Vector2(4.6, 0.9)], 0.42, 0.1)


static func _galaxy(l: Livery) -> void:
	# The paint itself is the sky; on it a constellation, drawn in light
	var white := _light(l, Color("e8f4ff"))
	var constellation := func(points: Array, links: Array, size: float) -> void:
		for link: Array in links:
			var a: Vector2 = points[link[0]]
			var b: Vector2 = points[link[1]]
			var gap := (b - a).normalized() * size * 1.5
			l.stroke([a + gap, b - gap], [0.08], white)
		for i in points.size():
			l.star(points[i], size * (1.5 if i % 3 == 0 else 1.0), white, 4, 0.34)
	l.on(["wing", "strip"], Livery.TOP)
	constellation.call([Vector2(2.6, 0.2), Vector2(3.8, 2.4), Vector2(5.4, 1.9), Vector2(6.9, 3.3), Vector2(8.3, 4.6), Vector2(6.2, 4.9), Vector2(4.2, 4.6)],
		[[0, 1], [1, 2], [2, 3], [3, 4], [3, 5], [5, 6], [6, 1]], 0.32)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	constellation.call([Vector2(-8.6, -0.1), Vector2(-6.8, 0.25), Vector2(-5.2, -0.15), Vector2(-3.0, 0.2), Vector2(-0.6, -0.1), Vector2(2.0, 0.25), Vector2(4.6, -0.05)],
		[[0, 1], [1, 2], [2, 3], [3, 4], [4, 5], [5, 6]], 0.18)
	l.on(["tail"], Livery.SIDE)
	constellation.call([Vector2(4.2, 1.0), Vector2(5.6, 1.7), Vector2(6.3, 2.9), Vector2(7.3, 1.3)], [[0, 1], [1, 2], [1, 3]], 0.22)


static func _leviathan(l: Livery) -> void:
	var tones := [Color("1c4f6b"), Color("245f7a"), Color("2b7384")]
	# Plates with light between them
	var plates := func(where: Array, view: int, area: Rect2, size: Vector2, gap: float) -> void:
		l.on(where, view, Livery.FLAT)
		l.rect(area.position, area.end, _light(l, Color("7dffd6")))
		l.lit = false
		l.patches(area, size, 8, func(_at: Vector2, n: int) -> Variant:
			return _paint(l, tones[absi(hash(n * 5)) % 3]), gap, 0.22, true)
	plates.call(["body", "spine"], Livery.TOP, Rect2(0, -13.5, 3.2, 23.5), Vector2(1.25, 1.35), 0.11)
	plates.call(["pod"], Livery.TOP, Rect2(3.0, 0, 3.4, 10.5), Vector2(1.15, 1.3), 0.11)
	plates.call(["wing", "strip"], Livery.TOP, Rect2(2, -6, 11, 13), Vector2(1.5, 1.6), 0.08)
	plates.call(["body", "pod", "trim"], Livery.SIDE, Rect2(-13.5, -3, 24, 6), Vector2(1.45, 1.1), 0.11)
	plates.call(["tail"], Livery.SIDE, Rect2(2, 0.5, 9, 5), Vector2(1.3, 1.1), 0.11)
	# Fins edged in light, a row of lamps along the side, and a slit eye
	var glow := _light(l, Color("7dffd6"))
	l.on(["wing"], Livery.TOP)
	l.stroke([Vector2(2, -4.75), Vector2(12.6, -0.7)], [0.3], glow)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	var dark := Color("0b1c29")
	l.lit = false
	l.stroke([Vector2(-12.4, -0.62), Vector2(-9.6, -0.42), Vector2(-7.4, -0.75)], [0.5, 0.5, 0.1], dark)
	for i in 9: # teeth
		l.shape(PackedVector2Array([Vector2(-12.2 + i * 0.5, -0.36 + i * 0.012), Vector2(-11.78 + i * 0.5, -0.35 + i * 0.012), Vector2(-11.98 + i * 0.5, -0.72)]), Color("eafff6"))
	l.shape(PackedVector2Array([Vector2(-10.9, 0.12), Vector2(-9.9, 0.72), Vector2(-9.0, 0.62), Vector2(-9.5, 0.12)]), dark)
	glow = _light(l, Color("7dffd6"))
	l.shape(PackedVector2Array([Vector2(-10.6, 0.19), Vector2(-9.88, 0.62), Vector2(-9.2, 0.55), Vector2(-9.6, 0.19)]), glow)
	l.lit = false
	l.shape(PackedVector2Array([Vector2(-9.95, 0.19), Vector2(-9.85, 0.6), Vector2(-9.68, 0.58), Vector2(-9.75, 0.19)]), dark)
	glow = _light(l, Color("7dffd6"))
	for i in 10:
		l.disc(Vector2(-6.4 + i * 1.45, -1.05 + 0.12 * sin(i * 1.1)), 0.24 - i * 0.012, glow, 8)


static func _prism(l: Livery) -> void:
	# The facets are in the paint; polished silver lines hold them together
	var white := _light(l, Color("ffffff"))
	l.on(["wing", "strip"], Livery.TOP)
	l.stroke([Vector2(2, -4.75), Vector2(12.6, -0.7)], [0.3], white)
	l.stroke([Vector2(2, 0.4), Vector2(6.4, 0.9), Vector2(12.6, 1.4)], [0.1], white)
	l.on(["body"], Livery.SIDE, Livery.FLAT)
	l.stroke([Vector2(-13, 0.1), Vector2(-9.0, 0.1), Vector2(-7.6, -0.5), Vector2(3.0, -0.5), Vector2(4.4, 0.4), Vector2(10, 0.4)], [0.12], white)
	l.on(["spine"], Livery.TOP)
	l.hoop(-20, 20, Color("2a1f4a"))
	l.on(["tail"], Livery.SIDE)
	l.star(Vector2(7.0, 2.6), 0.95, white, 4, 0.3, 0.0)
	l.star(Vector2(7.0, 2.6), 0.5, white, 4, 0.4, PI / 4)
