class_name Dome
extends RefCounted
## SHATTERED DOME: a farming colony that a falling mirror broke in two. Each half is
## built upright round the middle of the map, then moved to where it drifted. The halves
## match when turned about the vertical, so that neither side has better cover.

const RADIUS := 640.0
const GRASS: Array[Color] = [Color(0.36, 0.52, 0.34), Color(0.46, 0.60, 0.40), Color(0.62, 0.66, 0.44), Color(0.74, 0.82, 0.80)]
const CROPS: Array[Color] = [Color(0.30, 0.50, 0.26), Color(0.70, 0.64, 0.32), Color(0.45, 0.62, 0.34), Color(0.80, 0.87, 0.90), Color(0.56, 0.36, 0.26)]
const LEAVES: Array[Color] = [Color(0.22, 0.42, 0.30), Color(0.30, 0.50, 0.32), Color(0.66, 0.78, 0.80), Color(0.72, 0.52, 0.26)]
const WALLS: Array[Color] = [Color(0.84, 0.82, 0.78), Color(0.72, 0.74, 0.76), Color(0.80, 0.70, 0.60), Color(0.58, 0.66, 0.72)]
const SOIL := Color(0.42, 0.30, 0.23)
const METAL := Color(0.40, 0.44, 0.50)
const DARK := Color(0.24, 0.27, 0.32)
const STRUT := Color(0.82, 0.84, 0.86)
const ORANGE := Color(0.86, 0.44, 0.16)
const GLASS := Color(0.62, 0.88, 0.94)
const ICE := Color(0.74, 0.90, 0.98)
const WARM := Color(1.0, 0.84, 0.52)
const PINK := Color(1.0, 0.36, 0.74) ## lamps over the crops
const RED := Color(1.0, 0.22, 0.16)

var arena: Arena
var _rng := RandomNumberGenerator.new()
var _place := Transform3D.IDENTITY ## where what is being built has drifted to


static func build(a: Arena) -> void:
	Dome.new()._build(a)


func _build(a: Arena) -> void:
	arena = a
	Maps.face_off(a, Vector3(0, 130, 1000), Vector3(0, 130, -1000)) # looking along the break
	for side: float in [1.0, -1.0]:
		var turned := Basis(Vector3.UP, 0.0 if side > 0.0 else PI)
		var drifted := Transform3D(Basis.from_euler(Vector3(0.0, 0.0, -0.085)), Vector3(52, 0, 0))
		_place = Transform3D(turned) * drifted
		if side < 0.0:
			_place.origin.y -= 26.0
		_rng.seed = 7
		_ground()
		_city()
		_fields()
		_tram()
		_rim()
		_below()
		_rng.seed = 70 if side > 0.0 else 71
		_shell()
		_trees()
	_place = Transform3D.IDENTITY
	_rng.seed = 5
	_spire()
	_mirror(Transform3D(Basis.from_euler(Vector3(0.95, 0.5, 0.35)), Vector3(-385, 395, 215)), true)
	_mirror(Transform3D(Basis.from_euler(Vector3(-0.5, 0.9, -0.5)), Vector3(640, 640, -520)), false)
	_debris()
	a.add_gates([ # down the break, back over the city, under the floor and home round the outside
		Vector3(0, 60, 1050), Vector3(0, 60, 620), Vector3(120, 260, -80), Vector3(0, 60, -620),
		Vector3(-340, 170, -900), Vector3(-380, 150, 0), Vector3(-340, 170, 900), Vector3(0, -20, 1250),
		Vector3(256, -80, 900), Vector3(320, -95, 0), Vector3(256, -80, -900),
		Vector3(900, 120, -640), Vector3(980, 200, 160), Vector3(500, 60, 940),
	], {4: Vector3.BACK, 5: Vector3.BACK, 6: Vector3.BACK, 8: Vector3.FORWARD, 9: Vector3.FORWARD, 10: Vector3.FORWARD})
	a.clearings = [Vector4(0, 100, 0, 780.0), Vector4(0, -300, 0, 520.0)]
	for n in 11: # the opening line of fire stays free of rocks
		a.clearings.append(Vector4(0, 130, -1000 + n * 200, 110.0))
	a.scatter_rocks(63, 75, 12.0, 120.0)


# Pieces ------------------------------------------------------------------------

func _solid(p: Piece, color: Color, lit := false) -> void:
	arena.pieces.append(p.painted(color, lit))


func _show(p: Piece, color: Color, lit := false) -> void:
	arena.decor.append(p.painted(color, lit))


func _box(at: Vector3, size: Vector3, turn := 0.0) -> Piece:
	return Piece.box(_place * at, _place.basis * Basis(Vector3.UP, turn), size)


func _drum(a: Vector3, b: Vector3, ra: float, rb: float, sides := 8) -> Piece:
	return Piece.drum(_place * a, _place * b, ra, rb, sides)


func _beam(a: Vector3, b: Vector3, width: float) -> Piece:
	return Piece.beam(_place * a, _place * b, width)


func _flat(outline: Array[Vector3], y: float, thickness: float) -> Piece:
	var points := PackedVector3Array()
	for p in outline:
		points.append(_place * Vector3(p.x, y, p.z))
	return Piece.plate(points, _place.basis.y, thickness)


func _lamp(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	arena.add_beacon(_place * at, color, size, rate)


static func _round(angle: float, r: float, y := 0.0) -> Vector3:
	return Vector3(cos(angle) * r, y, sin(angle) * r)


func _pick(from: Array[Color]) -> Color:
	return from[_rng.randi() % from.size()]


## The jagged edge of the break, on the half where x is positive.
static func _edge(z: float) -> float:
	return 44.0 + 26.0 * sin(z * 0.021 + 0.8) + 17.0 * sin(z * 0.057) + absf(z) * 0.03


# One half ----------------------------------------------------------------------

func _ground() -> void:
	var step := 40.0
	for n in 32:
		var z0 := -RADIUS + n * step
		var z1 := z0 + step
		var outer0 := sqrt(maxf(RADIUS * RADIUS - z0 * z0, 0.0))
		var outer1 := sqrt(maxf(RADIUS * RADIUS - z1 * z1, 0.0))
		var in0 := minf(_edge(z0), outer0)
		var in1 := minf(_edge(z1), outer1)
		if maxf(outer0 - in0, outer1 - in1) < 20.0:
			continue
		var torn := _rng.randf_range(4.0, 26.0) # each layer broke off somewhere else
		var layers := [[-4.0, 8.0, 0.0, GRASS[n % 2]], [-14.0, 12.0, torn, SOIL.lightened(_rng.randf() * 0.12)], [-26.0, 12.0, torn * 0.35, METAL.darkened(_rng.randf() * 0.2)]]
		for layer: Array in layers:
			var outline: Array[Vector3] = [Vector3(minf(in0 + layer[2], outer0), 0, z0), Vector3(minf(in1 + layer[2], outer1), 0, z1), Vector3(outer1, 0, z1), Vector3(outer0, 0, z0)]
			var slab := _flat(outline, layer[0], layer[1])
			_solid(slab if layer[0] < -20.0 else slab.grown(), layer[3])
		# What ran through the ground sticks out of the break
		if n % 2 == 0 and absf(z0) < 560.0:
			var from := Vector3(in0 + 30.0, -26.0, z0 + 20.0)
			var to := from + Vector3(-_rng.randf_range(38, 62), _rng.randf_range(-16, 4), _rng.randf_range(-8, 8))
			_show(_drum(from, to, 3.4, 3.4, 6), [ORANGE, STRUT, DARK][n / 2 % 3])
			if n % 4 == 0:
				_lamp(to, Color(1.0, 0.62, 0.25), 13.0, -1.0)
	# The canal froze as it poured over the edge
	for z: float in [-150.0, 330.0]:
		var lip := _edge(z)
		var bank: Array[Vector3] = [Vector3(lip - 1, 0, z - 17), Vector3(lip - 1, 0, z + 17), Vector3(560, 0, z * 0.6 + 14), Vector3(560, 0, z * 0.6 - 14)]
		_show(_flat(bank, 0.4, 1.4).grown(), ICE)
		for n in 7:
			var top := Vector3(lip - 3.0 - (n % 3) * 4.0, 1.0, z - 15.0 + n * 5.0)
			_show(_drum(top, top + Vector3(-_rng.randf_range(4, 16), -_rng.randf_range(50, 130), _rng.randf_range(-5, 5)), 5.0, 0.4, 5).grown(), ICE.darkened(_rng.randf() * 0.15))


func _city() -> void:
	# Place, height, width and kind: 0 tower, 1 stepped, 2 round, 3 broken tower
	var plan := [
		[Vector3(190, 0, -40), 210.0, 40.0, 0], [Vector3(290, 0, 70), 150.0, 46.0, 1], [Vector3(175, 0, 120), 96.0, 38.0, 2],
		[Vector3(300, 0, -110), 120.0, 42.0, 3], [Vector3(175, 0, -230), 130.0, 36.0, 0], [Vector3(270, 0, -260), 62.0, 54.0, 1],
		[Vector3(215, 0, 245), 165.0, 36.0, 3], [Vector3(300, 0, 200), 74.0, 40.0, 2], [Vector3(130, 0, 350), 70.0, 44.0, 1],
		[Vector3(120, 0, -350), 90.0, 40.0, 2], [Vector3(330, 0, -20), 58.0, 34.0, 0],
	]
	for b: Array in plan:
		var foot: Vector3 = b[0]
		var tall: float = b[1]
		var wide: float = b[2]
		var wall := _pick(WALLS)
		var turn := _rng.randf_range(-0.3, 0.3)
		_show(_box(foot + Vector3(0, 0.6, 0), Vector3(wide * 1.7, 2.4, wide * 1.7), turn), Color(0.60, 0.62, 0.62))
		match int(b[3]):
			0, 3:
				var broken: bool = b[3] == 3
				var top := tall * (0.62 if broken else 1.0)
				_solid(_box(foot + Vector3(0, top * 0.5, 0), Vector3(wide, top, wide * 0.8), turn), wall)
				_solid(_box(foot + Vector3(0, top * 0.36, 0), Vector3(wide * 0.6, top * 0.72, wide * 1.15), turn), wall.darkened(0.16))
				_window_rows(foot, wide, wide * 0.8, 14.0, top - 8.0, turn, broken)
				if broken: # its top floats over the stump
					var lean := Basis.from_euler(Vector3(0.35, turn + 0.4, 0.5))
					var up := foot + Vector3(-18, top + 48, 14)
					_solid(Piece.box(_place * up, _place.basis * lean, Vector3(wide, tall * 0.34, wide * 0.8)), wall)
					_solid(Piece.box(_place * (up + lean * Vector3(0, tall * 0.17 + 3, 0)), _place.basis * lean, Vector3(wide * 1.08, 6, wide * 0.88)), ORANGE)
					for n in 6:
						var bar := foot + Basis(Vector3.UP, turn) * Vector3(wide * (n % 3 - 1) * 0.4, top - 2, wide * 0.32 * (1 if n < 3 else -1))
						_show(_beam(bar, bar + Vector3(_rng.randf_range(-6, 6), _rng.randf_range(10, 22), _rng.randf_range(-6, 6)), 1.4), DARK)
					_lamp(foot + Vector3(0, top + 4, 0), Color(1.0, 0.55, 0.22), 26.0, -1.0)
				else:
					_solid(_box(foot + Vector3(0, top + 3, 0), Vector3(wide * 1.08, 6, wide * 0.88), turn), DARK)
					_show(_beam(foot + Vector3(0, top, 0), foot + Vector3(0, top + 34, 0), 1.6), STRUT)
					_lamp(foot + Vector3(0, top + 35, 0), RED, 11.0, 0.5)
			1:
				for level in 3:
					var w := wide * (1.35 - level * 0.35)
					var h := tall / 3.0
					_solid(_box(foot + Vector3(0, h * (level + 0.5), 0), Vector3(w, h, w), turn), wall.darkened(level * 0.07))
					_show(_box(foot + Vector3(0, h * (level + 1) + 0.8, 0), Vector3(w * 0.94, 2.0, w * 0.94), turn).grown(), GRASS[(level + 1) % 3])
					_window_rows(foot + Vector3(0, h * level, 0), w, w, 9.0, h - 5.0, turn, false)
			2:
				_solid(_drum(foot, foot + Vector3(0, tall * 0.72, 0), wide * 0.55, wide * 0.55, 10), wall)
				_solid(_drum(foot + Vector3(0, tall * 0.72, 0), foot + Vector3(0, tall, 0), wide * 0.55, wide * 0.2, 10), ORANGE.lerp(wall, 0.35))
				for level in int(tall * 0.72 / 18.0):
					_show(_drum(foot + Vector3(0, 11 + level * 18, 0), foot + Vector3(0, 14 + level * 18, 0), wide * 0.565, wide * 0.565, 10), WARM if _rng.randf() < 0.5 else DARK, true)


## Lit and dark bands of windows on all four walls.
func _window_rows(foot: Vector3, wide: float, deep: float, from: float, to: float, turn: float, broken: bool) -> void:
	var y := from
	while y < to:
		for wall in 4:
			var along := (wide if wall % 2 == 0 else deep) * 0.84
			var out := Basis(Vector3.UP, turn + wall * PI * 0.5)
			var on := _rng.randf() < (0.22 if broken else 0.55)
			var share := _rng.randf_range(0.35, 1.0)
			var shift := (1.0 - share) * along * 0.5 * (1.0 if _rng.randf() < 0.5 else -1.0)
			var at := foot + Vector3(0, y, 0) + out * Vector3(shift, 0, (deep if wall % 2 == 0 else wide) * 0.5)
			_show(_box(at, Vector3(along * share, 3.4, 1.4), turn + wall * PI * 0.5), WARM.darkened(_rng.randf() * 0.2) if on else DARK, on)
		y += 13.0


## Rings of crop beds, some under long lit tunnels.
func _fields() -> void:
	for ring in 2:
		for n in 14:
			var a0 := -PI / 2 + 0.16 + n * (PI - 0.32) / 14.0
			var a1 := a0 + (PI - 0.32) / 14.0 - 0.03
			var r0 := 405.0 + ring * 100.0
			var crop := _pick(CROPS)
			for row in 5:
				var near := r0 + row * 17.0
				var outline: Array[Vector3] = [_round(a0, near), _round(a1, near), _round(a1, near + 11.0), _round(a0, near + 11.0)]
				_show(_flat(outline, 1.8, 4.0).grown(), crop.darkened(_rng.randf() * 0.12 + 0.08 * (row % 2)))
			if (n + ring * 2) % 5 == 2: # a growing tunnel
				var a := (a0 + a1) * 0.5
				var one := _round(a - 0.075, r0 + 42.0, 5.0)
				var other := _round(a + 0.075, r0 + 42.0, 5.0)
				_solid(_drum(one, other, 17.0, 17.0, 8), Color(0.86, 0.80, 0.86))
				for k in 4:
					var at := one.lerp(other, (k + 0.5) / 4.0)
					var way := (other - one).normalized() * 3.0
					_show(_drum(at - way, at + way, 17.8, 17.8, 8), PINK, true)
				_lamp(one.lerp(other, 0.5) + Vector3(0, 14, 0), PINK, 42.0)


func _trees() -> void:
	for n in 130:
		var a := _rng.randf_range(-1.35, 1.35)
		var r: float = [_rng.randf_range(95, 385), _rng.randf_range(492, 503)][int(n % 5 == 0)]
		var at := _round(a, r)
		if at.x < _edge(at.z) + 14.0:
			continue
		var tall := _rng.randf_range(12, 26)
		var tint := _pick(LEAVES)
		_show(_drum(at, at + Vector3(0, tall * 0.4, 0), 1.4, 1.0, 4).grown(), SOIL)
		_show(_drum(at + Vector3(0, tall * 0.25, 0), at + Vector3(0, tall * 0.75, 0), tall * 0.28, tall * 0.1, 6).grown(), tint)
		_show(_drum(at + Vector3(0, tall * 0.55, 0), at + Vector3(0, tall, 0), tall * 0.2, 0.1, 6).grown(), tint.lightened(0.08))


## A raised track round the city, with a stranded train.
func _tram() -> void:
	var r := 385.0
	var high := 58.0
	var count := 14
	for n in count:
		var a0 := -PI / 2 + 0.17 + n * (PI - 0.34) / count
		var a1 := a0 + (PI - 0.34) / count
		if n == 9: # fallen
			_solid(_beam(_round(a0, r, high), _round(a1, r + 12, 8), 9.0), STRUT)
			_lamp(_round(a0, r, high), Color(1.0, 0.6, 0.25), 18.0, -1.0)
			continue
		_solid(_beam(_round(a0, r, high), _round(a1, r, high), 9.0), STRUT)
		_solid(_beam(_round(a0, r, 0), _round(a0, r, high), 7.0), METAL)
		_show(_beam(_round(a0, r, high + 5.2), _round(a1, r, high + 5.2), 1.6), ORANGE, true)
	for n in 3:
		var a := -0.62 + n * 0.115
		var way := _round(a, 1.0).cross(Vector3.UP)
		var middle := _round(a, r, high + 13.0)
		_solid(_beam(middle - way * 19.0, middle + way * 19.0, 15.0), Color(0.90, 0.90, 0.88))
		_show(_beam(middle - way * 16.0 + Vector3(0, 2, 0), middle + way * 16.0 + Vector3(0, 2, 0), 15.8), Color(0.16, 0.34, 0.46))


## The wall the glass stands on, with docks for visiting ships.
func _rim() -> void:
	var count := 24
	for n in count:
		var a0 := -PI / 2 + 0.11 + n * (PI - 0.22) / count
		var a1 := a0 + (PI - 0.22) / count
		if n in [6, 17]: # blown out
			continue
		var one := _round(a0, RADIUS)
		var other := _round(a1, RADIUS)
		var out := _round((a0 + a1) * 0.5, 1.0)
		for part: Array in [[-30.0, 34.0, 26.0, METAL], [4.0, 34.0, 16.0, STRUT.darkened(0.12)]]:
			var low := PackedVector3Array()
			var high := PackedVector3Array()
			for p: Vector3 in [one - out * part[2] * 0.5, other - out * part[2] * 0.5, other + out * part[2] * 0.5, one + out * part[2] * 0.5]:
				low.append(_place * (p + Vector3(0, part[0], 0)))
				high.append(_place * (p + Vector3(0, part[0] + part[1], 0)))
			_solid(Piece.between(low, high), part[3])
		_show(_beam(one + out * 8.4 + Vector3(0, 26, 0), other + out * 8.4 + Vector3(0, 26, 0), 3.0), WARM if n % 3 else ORANGE, n % 3 > 0)
		if n % 4 == 1:
			_solid(_drum(one + Vector3(0, -40, 0), one + Vector3(0, 62, 0), 20.0, 13.0, 6), DARK.lightened(0.1))
			_lamp(one + Vector3(0, 66, 0), RED, 14.0, 0.4)
	for a: float in [-0.55, 0.42]: # docking arms
		var from := _round(a, RADIUS + 8.0, -10)
		var to := _round(a, RADIUS + 165.0, -10)
		_solid(_beam(from, to, 18.0), STRUT.darkened(0.2))
		_solid(_drum(to + Vector3(0, -16, 0), to + Vector3(0, 16, 0), 34.0, 34.0, 10), METAL.lightened(0.1))
		_show(_drum(to + Vector3(0, -3, 0), to + Vector3(0, 3, 0), 34.8, 34.8, 10), ORANGE, true)
		_lamp(to + Vector3(0, 22, 0), Color(0.4, 1.0, 0.6), 14.0, 0.8)


## Tanks, pipes and pillars between the ground and the split asteroid it stood on.
func _below() -> void:
	for spot: Vector3 in [Vector3(190, 0, 0), Vector3(400, 0, 180), Vector3(400, 0, -180), Vector3(200, 0, 390), Vector3(200, 0, -390)]:
		var top := Vector3(spot.x, -32, spot.z)
		_solid(_drum(top, top + Vector3(0, -108, 0), 32.0, 32.0, 10), WALLS[int(spot.x) % 2].darkened(0.1))
		_solid(_drum(top + Vector3(0, -108, 0), top + Vector3(0, -134, 0), 32.0, 12.0, 10), METAL)
		for y: float in [-24.0, -86.0]:
			_show(_drum(top + Vector3(0, y, 0), top + Vector3(0, y - 7, 0), 32.9, 32.9, 10), ORANGE)
	for spot: Vector3 in [Vector3(300, 0, 90), Vector3(300, 0, -90), Vector3(330, 0, 330), Vector3(330, 0, -330), Vector3(520, 0, 60), Vector3(520, 0, -60)]:
		_solid(_beam(Vector3(spot.x, -30, spot.z), Vector3(spot.x * 0.86, -240, spot.z * 0.86), 13.0), METAL)
	for n in 5: # pipes hanging under the floor, and lamps for whoever flies there
		var z := -400.0 + n * 200.0
		_solid(_beam(Vector3(_edge(z) + 24, -42, z), Vector3(500 - absf(z) * 0.3, -42, z), 9.0), [ORANGE, STRUT][n % 2])
		for x: float in [150.0, 330.0]:
			_show(_box(Vector3(x, -33.5, z + 40), Vector3(44, 3, 6)), Color(0.55, 0.92, 1.0), true)
			_lamp(Vector3(x, -40, z + 40), Color(0.4, 0.8, 1.0), 46.0)
	for n in 2:
		var at := Vector3(330, -345, 175.0 * (1 if n else -1))
		arena.add_rock(_place * at, 196.0 - n * 14.0, 5, _place.basis * Basis.from_euler(Vector3(n * 2.0, 1.0 + n, 0.5)))


## The glass: a frame of triangles, most of its panes gone.
func _shell() -> void:
	var beams := {}
	var points := MeshKit.ico(2)
	var tilt := Basis.from_euler(Vector3(0.35, 0.2, 0.1))
	for i in range(0, points.size(), 3):
		var corners: Array[Vector3] = []
		var middle := Vector3.ZERO
		for k in 3:
			var p := tilt * points[i + k]
			middle += p / 3.0
			if p.y < 0.1: # the lowest row stands on the wall
				p = Vector3(p.x, 0.055, p.z).normalized()
			corners.append(p * RADIUS)
		if middle.y < 0.06 or middle.x < 0.02:
			continue
		var harm := _harm(middle * RADIUS)
		if harm > 1.0:
			continue
		for k in 3:
			var a := corners[k]
			var b := corners[(k + 1) % 3]
			var key := Vector3i(((a + b) * 0.1).round())
			if beams.has(key) or minf(a.x, b.x) < 0.0:
				continue
			beams[key] = true
			_strut(a, b)
		var chance := _rng.randf()
		var out := middle.normalized()
		if harm < 0.25 and chance < 0.34:
			_glass(corners, out, 5.0, true)
		elif chance < 0.85: # what is left of a pane, in one or two corners
			for k in 3:
				if _rng.randf() < 0.45:
					var tip := corners[k]
					var one := tip.lerp(corners[(k + 1) % 3], _rng.randf_range(0.14, 0.42))
					var other := tip.lerp(corners[(k + 2) % 3], _rng.randf_range(0.14, 0.42))
					_glass([tip, one, other], out, 2.0, false)


## How badly the dome was hit there: above 1 nothing is left.
func _harm(p: Vector3) -> float:
	var most := maxf(1.45 - (p.x - 40.0) / 130.0, 0.0) # along the break
	var world := _place * p
	most = maxf(most, 1.75 - world.distance_to(Vector3(-385, 395, 215)) / 175.0)
	most = maxf(most, 1.6 - world.distance_to(Vector3(400, 380, -280)) / 150.0)
	return most


func _strut(a: Vector3, b: Vector3) -> void:
	var harm := maxf(_harm(a), _harm(b))
	if harm > 0.85: # snapped
		var whole := a if _harm(a) < _harm(b) else b
		var gone := b if whole == a else a
		var tip := whole.lerp(gone, _rng.randf_range(0.3, 0.7)) + Vector3(_rng.randf_range(-14, 14), _rng.randf_range(-20, 6), _rng.randf_range(-14, 14))
		_solid(_beam(whole, tip, 9.0), STRUT.darkened(0.15))
		_show(Piece.box(_place * tip, _place.basis * Basis.looking_at(tip - whole), Vector3(7, 7, 5)), Color(1.0, 0.5, 0.18), true)
		return
	_solid(_beam(a, b, 9.0), STRUT)
	if _rng.randf() < 0.3:
		_lamp(a * 1.012, Color(0.75, 0.95, 1.0), 9.0)


func _glass(corners: Array[Vector3], out: Vector3, thickness: float, solid: bool) -> void:
	var points := PackedVector3Array()
	for c in corners:
		points.append(_place * c)
	var pane := Piece.plate(points, _place.basis * out, thickness).as_glass(GLASS.darkened(_rng.randf() * 0.15))
	if solid:
		arena.pieces.append(pane)
	else:
		arena.decor.append(pane)


# Drifting in between -------------------------------------------------------------

## The mast that held up the dome, snapped and turning slowly in the break.
func _spire() -> void:
	var lower := Transform3D(Basis.from_euler(Vector3(0.18, 0, 0.42)), Vector3(18, -70, 10))
	var upper := Transform3D(Basis.from_euler(Vector3(-0.55, 0, -0.62)), Vector3(-30, 270, -30))
	for part: Array in [[lower, 230.0, 24.0, 20.0], [upper, 260.0, 19.0, 11.0]]:
		_place = part[0]
		var half: float = part[1] * 0.5
		_solid(_drum(Vector3(0, -half, 0), Vector3(0, half, 0), part[2], part[3], 8), STRUT)
		for n in 5:
			var y := lerpf(-half, half, (n + 0.5) / 5.0)
			var r := lerpf(part[2], part[3], (n + 0.5) / 5.0)
			_solid(_drum(Vector3(0, y - 5, 0), Vector3(0, y + 5, 0), r + 9, r + 9, 8), METAL)
			_show(_drum(Vector3(0, y - 1.5, 0), Vector3(0, y + 1.5, 0), r + 9.8, r + 9.8, 8), Color(0.5, 0.9, 1.0), n % 2 == 0)
		for n in 7:
			var from := _round(n * 0.9, part[2] * 0.7, half * (1 if part[0] == lower else -1))
			_show(_beam(from, from * Vector3(1.3, 1.0 + _rng.randf_range(0.08, 0.22), 1.3), 2.6), Color(1.0, 0.5, 0.18) if n % 3 == 0 else DARK, n % 3 == 0)
		_lamp(Vector3(0, half * (1 if part[0] == lower else -1), 0), Color(1.0, 0.55, 0.25), 44.0, -1.0)
	_place = Transform3D.IDENTITY


## One of the great mirrors that gave the farms their sunlight.
func _mirror(at: Transform3D, stuck: bool) -> void:
	_place = at
	var r := 190.0
	for n in 12:
		var a0 := TAU * n / 12
		var a1 := TAU * (n + 1) / 12
		if not (stuck and n in [3, 4]) and not (not stuck and n in [8, 9, 10]):
			_solid(_beam(_round(a0, r), _round(a1, r), 11.0), ORANGE)
		if n % 2 == 0:
			_solid(_beam(_round(a0, 26), _round(a0, r), 7.0), METAL)
		for ring in 2:
			if _rng.randf() < (0.30 if ring else 0.12):
				continue
			var near := 28.0 + ring * 82.0
			var far := near + 76.0
			var pane: Array[Vector3] = [_round(a0 + 0.02, near), _round(a1 - 0.02, near), _round(a1 - 0.02, far), _round(a0 + 0.02, far)]
			_solid(_flat(pane, 4.0 + _rng.randf_range(-3, 3), 4.5), Color(0.84, 0.93, 1.0).darkened(_rng.randf() * 0.18))
	_solid(_drum(Vector3(0, -34, 0), Vector3(0, 12, 0), 28.0, 20.0, 8), METAL)
	_solid(_drum(Vector3(0, -120, 0), Vector3(0, -34, 0), 9.0, 9.0, 6), STRUT)
	_lamp(Vector3(0, 18, 0), RED, 30.0, 0.35)
	_place = Transform3D.IDENTITY


## Everything the air took with it when it left.
func _debris() -> void:
	for n in 260:
		var along := _rng.randf_range(-720, 720)
		var at := Vector3(_rng.randfn() * 75.0, 60.0 + _rng.randfn() * 210.0, along)
		if n % 3 == 0: # above the holes in the glass
			at = Vector3(_rng.randf_range(-600, 600), _rng.randf_range(420, 860), _rng.randf_range(-600, 600))
		var turned := Basis.from_euler(Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU)
		_place = Transform3D(turned, at)
		match n % 6:
			0, 1:
				var shard := PackedVector3Array([at + turned.x * _rng.randf_range(4, 13), at + turned.z * _rng.randf_range(3, 9), at - turned.x * _rng.randf_range(2, 8)])
				arena.decor.append(Piece.plate(shard, turned.y, 0.8).as_glass(GLASS))
			2:
				_show(_drum(Vector3.ZERO, Vector3(0, 9, 0), 1.2, 1.0, 4).grown(), SOIL)
				_show(_drum(Vector3(0, 5, 0), Vector3(0, 21, 0), 5.6, 0.2, 6).grown(), _pick(LEAVES))
			3:
				_show(_drum(Vector3(0, -2, 0), Vector3(0, 3, 0), _rng.randf_range(3, 8), _rng.randf_range(1, 5), 6).grown(), SOIL)
			4:
				_show(_box(Vector3.ZERO, Vector3(5, 5, 11)), [ORANGE, STRUT, Color(0.25, 0.5, 0.6)][n / 6 % 3])
			5:
				_show(_beam(Vector3(0, -_rng.randf_range(6, 16), 0), Vector3(0, 12, 0), 1.8), STRUT)
	_place = Transform3D.IDENTITY
	for n in 10: # slabs of ground big enough to hide behind, matching on both sides
		var angle := n * 2.4
		var spot := Vector3(38.0 * sin(angle), -40.0 + n * 34.0, 190.0 + n * 47.0)
		var lean := Basis.from_euler(Vector3(n * 0.7, n * 1.3, n * 0.4))
		for half in 2:
			_place = Transform3D(Basis(Vector3.UP, PI * half)) * Transform3D(lean, spot)
			var wide := 20.0 + (n % 4) * 6.0
			_solid(_drum(Vector3(0, -7, 0), Vector3(0, 0, 0), wide * 0.6, wide, 7).grown(), SOIL)
			_solid(_drum(Vector3(0, 0, 0), Vector3(0, 4, 0), wide, wide * 0.95, 7).grown(), GRASS[n % 3])
	_place = Transform3D.IDENTITY
