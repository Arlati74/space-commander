class_name Titan
extends RefCounted
## The map FALLEN TITAN: a warship two kilometres long, broken into six pieces.
## Its hull is one tapered shape, described along its length from bow (0) to stern
## (2000). Each piece shows a stretch of it, then drifts and rolls a little.
## Ship space: the bow points to +Z, and the middle of the ship is the origin.

const LENGTH := 2000.0
const STEP := 50.0 ## one row of armour plates
const THICK := 14.0
## Half the outline of the hull, as parts of its half width and half height.
const OUTLINE: Array[Vector2] = [Vector2(0.45, 1.0), Vector2(0.86, 0.55), Vector2(1.0, 0.04), Vector2(0.80, -0.60), Vector2(0.36, -1.0),
	Vector2(-0.36, -1.0), Vector2(-0.80, -0.60), Vector2(-1.0, 0.04), Vector2(-0.86, 0.55), Vector2(-0.45, 1.0)]
## Along the ship: where, half width, half height.
const SHAPE: Array[Vector3] = [Vector3(0, 92, 80), Vector3(200, 112, 94), Vector3(450, 142, 114), Vector3(1000, 156, 120), Vector3(1500, 168, 124), Vector3(1750, 158, 118), Vector3(2000, 138, 108)]

const PLATING: Array[Color] = [Color(0.80, 0.81, 0.80), Color(0.70, 0.73, 0.76), Color(0.58, 0.64, 0.71), Color(0.40, 0.47, 0.58), Color(0.33, 0.39, 0.51)]
const LINING := Color(0.52, 0.50, 0.50)
const FRAME := Color(0.52, 0.47, 0.43)
const DARK := Color(0.24, 0.26, 0.31)
const RED := Color(0.66, 0.16, 0.13)
const HOT := Color(1.0, 0.42, 0.10)
const WINDOW := Color(1.0, 0.86, 0.55)
const CORE := Color(0.35, 0.95, 1.0)

var _a: Arena
var _at := Transform3D.IDENTITY ## from ship space to the map, for the piece being built
var _rng := RandomNumberGenerator.new()


static func build(a: Arena) -> void:
	Titan.new()._build(a)


func _build(a: Arena) -> void:
	_a = a
	_rng.seed = 44
	Maps.face_off(a, Vector3(-900, 0, -20), Vector3(900, 0, -20))
	var bow := _drift(190, Vector3(-62, 44, 105), Vector3(0.07, -0.12, 0.30))
	var hangar := _drift(620, Vector3(12, 8, 34), Vector3(0.03, 0.05, -0.12))
	var ribs := _drift(1000, Vector3(0, -8, 0), Vector3(-0.03, 0.0, 0.07))
	var reactor := _drift(1395, Vector3(-16, 8, -48), Vector3(-0.04, -0.07, 0.20))
	var engines := _drift(1800, Vector3(48, -44, -125), Vector3(0.07, 0.13, -0.24))
	a.add_gates([
		Vector3(-50, 50, 1370), bow * _spot(190), ribs * _spot(1000), reactor * (_spot(1395) + Vector3(92, 0, 0)), engines * _spot(1800), engines * _spot(2210),
		Vector3(560, 60, -1330), Vector3(600, 120, -420), hangar * (_spot(620) + Vector3(200, 0, 0)), hangar * (_spot(620) + Vector3(-200, 0, 0)),
		Vector3(-520, 60, 760),
	], {1: Vector3.FORWARD, 2: Vector3.FORWARD, 3: Vector3.FORWARD, 4: engines.basis * Vector3.FORWARD, 5: engines.basis * Vector3.FORWARD, 8: Vector3.LEFT, 9: Vector3.LEFT})
	_at = bow
	_bow()
	_at = hangar
	_hangar()
	_at = ribs
	_ribs()
	_at = reactor
	_reactor()
	_at = engines
	_engines()
	_at = Transform3D(Basis.from_euler(Vector3(0.12, 0.35, -0.16)), Vector3(0, 330, -40))
	_tower()
	_at = Transform3D.IDENTITY
	for gap: Array in [[bow, 380.0, hangar, 430.0], [hangar, 810.0, ribs, 850.0], [ribs, 1150.0, reactor, 1220.0], [reactor, 1570.0, engines, 1620.0]]:
		_cables(gap[0], gap[1], gap[2], gap[3])
	_debris()
	for z in 9:
		a.clearings.append(Vector4(0, 40, 1200 - z * 300, 430))
	for n in 7: # the way in stays clear of rocks for both sides
		for side: float in [-1.0, 1.0]:
			a.clearings.append(Vector4(side * (300 + n * 100), 0, -20, 170))
	a.scatter_rocks(44, 70, 12.0, 105.0)


# The hull -----------------------------------------------------------------------

## Middle of the ship at a distance from the bow.
static func _spot(s: float) -> Vector3:
	return Vector3(0, 0, LENGTH * 0.5 - s)


static func _drift(s: float, moved: Vector3, turned: Vector3) -> Transform3D:
	return Transform3D(Basis.from_euler(turned), _spot(s) + moved) * Transform3D(Basis.IDENTITY, -_spot(s))


## Half width and height there.
static func _size(s: float) -> Vector2:
	for i in range(1, SHAPE.size()):
		if s <= SHAPE[i].x or i == SHAPE.size() - 1:
			var t := (s - SHAPE[i - 1].x) / (SHAPE[i].x - SHAPE[i - 1].x)
			return Vector2(lerpf(SHAPE[i - 1].y, SHAPE[i].y, t), lerpf(SHAPE[i - 1].z, SHAPE[i].z, t))
	return Vector2.ZERO


## A corner of the outline, `deep` metres under the skin.
static func _corner(s: float, i: int, deep := 0.0) -> Vector3:
	var o := OUTLINE[posmod(i, 10)] * (_size(s) - Vector2.ONE * deep)
	return Vector3(o.x, o.y, LENGTH * 0.5 - s)


func _solid(p: Piece, color: Color, lit := false) -> void:
	_a.pieces.append(p.painted(color, lit))


func _show(p: Piece, color: Color, lit := false) -> void:
	_a.decor.append(p.painted(color, lit))


func _box(at: Vector3, size: Vector3, color: Color, turned := Basis.IDENTITY) -> void:
	_solid(Piece.box(_at * at, _at.basis * turned, size), color)


func _trim(at: Vector3, size: Vector3, color: Color, lit := false, turned := Basis.IDENTITY) -> void:
	_show(Piece.box(_at * at, _at.basis * turned, size), color, lit)


func _drum(from: Vector3, to: Vector3, ra: float, rb: float, color: Color, sides := 8) -> void:
	_solid(Piece.drum(_at * from, _at * to, ra, rb, sides), color)


func _lamp(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	_a.add_beacon(_at * at, color, size, rate)


func _shade(color: Color, most := 0.07) -> Color:
	var f := 1.0 + _rng.randf_range(-most, most)
	return Color(color.r * f, color.g * f, color.b * f)


## Paint of a side: the armour is pale on top and dark blue below.
static func _side_paint(i: int) -> Color:
	return PLATING[0] if i == 9 else PLATING[[1, 2, 3, 4, 4][i if i < 5 else 8 - i] if i != 4 else 4]


## The hull from one place to another, torn at both ends. `holes` maps a row number to
## the sides missing there: 0 to 4 down the right, 5 to 8 up the left, 9 on top.
func _hull(from: float, to: float, holes := {}, tear := 34.0) -> void:
	var rows := roundi((to - from) / STEP)
	var ends: Array[PackedFloat32Array] = [PackedFloat32Array(), PackedFloat32Array()]
	for i in 10: # how far each corner is torn away; every other one more
		for e in 2:
			ends[e].append(tear * (_rng.randf_range(0.0, 0.35) + (0.65 if (i + e) % 2 else 0.0)))
	for row in rows:
		var gone: Array = holes.get(row, [])
		for i in 10:
			if i in gone:
				continue
			var j := (i + 1) % 10
			var a := from + row * STEP
			var b := a + STEP
			var s: Array[float] = [a, a, b, b]
			if row == 0:
				s[0] += ends[0][i]
				s[1] += ends[0][j]
			if row == rows - 1:
				s[3] -= ends[1][i]
				s[2] -= ends[1][j]
			_plate(s, i, j)
			if row == 0:
				_glowing_edge(s[0], s[1], i, j)
			if row == rows - 1:
				_glowing_edge(s[3], s[2], i, j)
		if row > 0: # frames between the rows, snapped where the plates on both sides are gone
			_frame(from + row * STEP, gone.filter(func(i: int) -> bool: return i in holes.get(row - 1, [])))


## One piece of armour between corners i and j, with a raised panel and a dark lining.
func _plate(s: Array[float], i: int, j: int) -> void:
	var corners: Array[int] = [i, j, j, i]
	var over := PackedVector3Array()
	var under := PackedVector3Array()
	for k in 4:
		over.append(_at * _corner(s[k], corners[k]))
		under.append(_at * _corner(s[k], corners[k], THICK))
	var paint := _shade(_side_paint(i))
	_solid(Piece.between(over, under), paint)
	var middle := (over[0] + over[1] + over[2] + over[3]) * 0.25
	var out := (over[1] - over[0]).cross(over[2] - over[0]).normalized()
	if out.dot(middle - under[0]) < 0.0:
		out = -out
	var style := _rng.randi() % 4
	var panel := PackedVector3Array()
	for p in over:
		panel.append(middle + (p - middle) * (0.80 if style else 0.62) + out * 0.9)
	_show(Piece.plate(panel, out, 2.0), _shade(paint.lightened(0.07) if style != 3 else paint.darkened(0.22), 0.04))
	var lining := PackedVector3Array()
	var center := (under[0] + under[1] + under[2] + under[3]) * 0.25
	for p in under:
		lining.append(center + (p - center) * 0.94 - out * 0.4)
	_show(Piece.plate(lining, out, 1.0), _shade(LINING, 0.15))


## Lamps along the inside, some of them dead or failing.
func _work_lights(from: float, to: float, color: Color, corners: Array[int]) -> void:
	for i in corners:
		var s := from
		while s < to:
			if _rng.randf() < 0.8:
				_show(Piece.beam(_at * _corner(s, i, THICK + 5.0), _at * _corner(s + 26, i, THICK + 5.0), 2.4), color, true)
			else:
				_lamp(_corner(s + 13, i, THICK + 6.0), color, 24.0, -1.0)
			s += STEP


## Metal still glowing where the hull tore.
func _glowing_edge(sa: float, sb: float, i: int, j: int) -> void:
	for deep: float in [1.0, THICK - 1.0]:
		if _rng.randf() < 0.35:
			continue
		var a := _at * _corner(sa, i, deep)
		var b := _at * _corner(sb, j, deep)
		_show(Piece.beam(a, b, 1.7), HOT.lerp(Color(0.85, 0.18, 0.06), _rng.randf()), true)
	if _rng.randf() < 0.3:
		_lamp(_corner(sa, i, 7.0), HOT, 26.0, -1.0)


func _frame(s: float, gone: Array) -> void:
	for i in 10:
		var j := (i + 1) % 10
		var a := _at * _corner(s, i, THICK + 2.0)
		var b := _at * _corner(s, j, THICK + 2.0)
		if i in gone:
			var stubs := []
			if not posmod(i - 1, 10) in gone:
				stubs.append([a, b])
			if not j in gone:
				stubs.append([b, a])
			for end: Array in stubs:
				_solid(Piece.beam(end[0], end[0].lerp(end[1], 0.2), 6.0), FRAME)
				_show(Piece.beam(end[0].lerp(end[1], 0.2), end[0].lerp(end[1], 0.22), 4.0), HOT, true)
		else:
			_show(Piece.beam(a, b, 5.0), FRAME)


## Floors that stop in mid air, seen in the broken ends.
func _torn_decks(s: float, long: float) -> void:
	for y: float in [-0.42, 0.06, 0.5]:
		for side: float in [-1.0, 1.0]:
			var size := _size(s) - Vector2.ONE * THICK
			var wide := size.x * (0.96 - absf(y) * 0.32)
			var from := wide - _rng.randf_range(22, 34)
			var z := LENGTH * 0.5 - s
			var outline := PackedVector3Array([Vector3(wide, 0, z + long), Vector3(from + 9, 0, z + long * 0.8), Vector3(from, 0, z), Vector3(from + 12, 0, z - long * 0.9), Vector3(wide, 0, z - long)])
			for k in outline.size():
				outline[k] = _at * Vector3(outline[k].x * side, y * size.y, outline[k].z)
			_solid(Piece.plate(outline, _at.basis.y, 5.0), _shade(FRAME))
			_trim(Vector3((from + 9) * side, y * size.y - 3.4, z), Vector3(4, 1.4, long * 0.9), WINDOW, true)


## Rows of lit windows on the sides, with gaps where the power is out.
func _windows(from: float, to: float, parts: Array[float], side: float, i := 1) -> void:
	for part in parts:
		var s := from
		while s < to:
			var run := _rng.randi_range(2, 6)
			if _rng.randf() < 0.62:
				var a := _corner(s, i, -2.0).lerp(_corner(s, i + 1, -2.0), part)
				var b := _corner(s + run * 7.0, i, -2.0).lerp(_corner(s + run * 7.0, i + 1, -2.0), part)
				a.x *= side
				b.x *= side
				_show(Piece.beam(_at * a, _at * b, 2.6), WINDOW.lerp(Color(0.7, 0.9, 1.0), 0.6 if _rng.randf() < 0.2 else 0.0), true)
			s += run * 7.0 + 6.0


## A gun house with long barrels. `up` is the side of the hull it stands on.
func _turret(at: Vector3, up: Vector3, aim: float, raise: float, size := 1.45) -> void:
	var side := up.cross(Vector3.BACK).normalized()
	var stand := Basis(side, up, side.cross(up)) * Basis(Vector3.UP, aim)
	_drum(at - up * 6.0, at + up * 9.0 * size, 25 * size, 22 * size, DARK, 10)
	_box(at + up * 17.0 * size, Vector3(36, 17, 42) * size, PLATING[0], stand)
	_box(at + stand * Vector3(0, 27, 6) * size, Vector3(20, 6, 22) * size, RED, stand)
	for x: float in [-10.0, 0.0, 10.0]:
		var from := at + stand * Vector3(x, 18, -18) * size
		var to := at + stand * Vector3(x, 18 + 74 * sin(raise), -18 - 74 * cos(raise)) * size
		_drum(from, to, 3.2 * size, 2.4 * size, DARK, 6)


func _mast(at: Vector3, tall: float) -> void:
	_drum(at, at + Vector3(0, tall, 0), 3.0, 2.0, FRAME, 6)
	for y: float in [0.45, 0.7]:
		_trim(at + Vector3(0, tall * y, 0), Vector3(tall * 0.35, 1.6, 1.6), FRAME)
	_lamp(at + Vector3(0, tall + 2, 0), Color(1.0, 0.2, 0.15), 22.0, 0.5)


# The pieces ----------------------------------------------------------------------

## A blunt prow around the barrel of the ship's main gun, with armoured jaws ahead of it.
func _bow() -> void:
	_hull(0, 380, {3: [1], 4: [1, 2], 5: [6]})
	for up: float in [1.0, -1.0]:
		for part in 2: # jaws
			var root := PackedVector3Array()
			var tip := PackedVector3Array()
			var z := 1000.0 + part * 90.0
			var grow := 1.0 - part * 0.24
			for c: Vector2 in [Vector2(-1, 0), Vector2(1, 0), Vector2(0.72, 1), Vector2(-0.72, 1)]:
				root.append(_at * Vector3(c.x * 78 * grow, up * (56 + c.y * 40 * grow), z - 14 * (1 - part)))
				tip.append(_at * Vector3(c.x * 78 * (grow - 0.24), up * (56 + c.y * 40 * (grow - 0.32)), z + 90))
			_solid(Piece.between(root, tip), PLATING[0] if up > 0 else PLATING[3])
		_trim(Vector3(0, up * 55, 1085), Vector3(16, 3, 180), CORE, true)
		_lamp(Vector3(0, up * 58, 1184), CORE, 40.0, 0.4)
	for n in 6: # the rings and rails of the gun
		var s := 40.0 + n * 58.0
		for i in 10:
			var a := _corner(s, i, THICK + 4.0)
			var b := _corner(s, i + 1, THICK + 4.0)
			_solid(Piece.beam(_at * a, _at * b, 9.0), DARK)
			if n % 2 == 0:
				_show(Piece.beam(_at * a.lerp(Vector3(0, 0, a.z), 0.09), _at * b.lerp(Vector3(0, 0, b.z), 0.09), 2.0), CORE, true)
	for i: int in [0, 3, 5, 8]:
		_show(Piece.beam(_at * _corner(20, i, THICK + 10.0), _at * _corner(345, i, THICK + 10.0), 2.6), CORE.darkened(0.15), true)
	for side: float in [-1.0, 1.0]:
		_windows(60, 330, [0.35, 0.7], side)
		_trim(Vector3(side * 114, 6, 800), Vector3(6, 7, 230), RED, false, Basis(Vector3.UP, side * -0.13)) # a stripe under the windows
	_turret(Vector3(0, 98, 735), Vector3.UP, 2.6, 0.25)
	_turret(Vector3(0, -96, 760), Vector3.DOWN, 0.5, 0.1)
	_torn_decks(352, 26)


## The flight deck, open to space on both sides.
func _hangar() -> void:
	var doors := {}
	for row in range(1, 7):
		doors[row] = [1, 2, 6, 7]
	doors[3].append(9)
	_hull(430, 830, doors)
	var z := 1000.0 - 630.0
	_box(Vector3(0, -80, z), Vector3(226, 8, 330), Color(0.33, 0.36, 0.41)) # the deck
	for side: float in [-1.0, 1.0]:
		_box(Vector3(side * 124, 68, z), Vector3(12, 12, 320), RED) # lintels over the doors
		for n in 14:
			_trim(Vector3(side * 100, -75.4, z - 150 + n * 23), Vector3(4, 1.6, 9), Color(0.5, 1.0, 0.6), true)
			if n % 3 == 0:
				_trim(Vector3(side * 124, 60.6, z - 140 + n * 22), Vector3(8, 2, 30), WINDOW, true)
		for n in 4:
			_trim(Vector3(side * 58, -75.6, z - 112 + n * 75), Vector3(70, 1.2, 3), Color(0.9, 0.75, 0.2))
			_trim(Vector3(side * 24, -75.6, z - 75 + n * 75), Vector3(3, 1.2, 66), Color(0.9, 0.75, 0.2))
		for n in 2: # cranes under the roof
			_box(Vector3(side * 45, 84, z - 90 + n * 180), Vector3(14, 12, 70), Color(0.85, 0.62, 0.15))
	for n in 12: # cargo left behind, the same for either side
		var spot := Vector3(_rng.randf_range(18, 100), 0, z + _rng.randf_range(-150, 150))
		if absf(spot.z - z - 10) < 48.0:
			continue
		var size: Vector3 = [Vector3(14, 12, 30), Vector3(20, 18, 18), Vector3(12, 9, 24)][n % 3]
		for side: float in [-1.0, 1.0]:
			_box(Vector3(spot.x * side, -76 + size.y * 0.5, spot.z), size, [RED, Color(0.85, 0.62, 0.15), Color(0.25, 0.45, 0.5)][n % 3], Basis(Vector3.UP, side * n * 0.7))
	for x: float in [-68.0, 68.0]: # fighters that never left
		for dz: float in [-105.0, 105.0]:
			_parked(Vector3(x, -70, z + dz), 0.4 * signf(x) + dz)
	_turret(Vector3(0, 118, 510), Vector3.UP, 0.3, 0.5)
	_turret(Vector3(0, -117, 330), Vector3.DOWN, -2.4, 0.2)
	_mast(Vector3(48, 112, 250), 85)
	for side: float in [-1.0, 1.0]:
		_windows(440, 480, [0.4, 0.75], side)
		_windows(790, 820, [0.4, 0.75], side)
	_work_lights(462, 800, Color(1.0, 0.95, 0.82), [0, 9])
	_torn_decks(462, 24)
	_torn_decks(798, 22)


func _parked(at: Vector3, turn: float) -> void:
	var b := Basis(Vector3.UP, turn)
	_box(at, Vector3(6, 6, 24), PLATING[1], b)
	_box(at + b * Vector3(0, -1, 5), Vector3(24, 4, 9), PLATING[3], b)
	_trim(at + b * Vector3(0, 2.6, -5), Vector3(3.4, 2.6, 7), CORE.darkened(0.4), false, b)


## The middle burned out: a spine, a keel and bare ribs, with a few plates hanging on.
func _ribs() -> void:
	var from := 850.0
	var to := 1160.0
	_drum(_corner(from - 24, 0) * Vector3(0, 0.94, 1), _corner(to + 26, 0) * Vector3(0, 0.94, 1), 15, 15, FRAME, 6)
	_drum(_corner(from, 4) * Vector3(0, 0.95, 1), _corner(to + 10, 4) * Vector3(0, 0.95, 1), 18, 18, PLATING[4], 6)
	for x: float in [-9.0, 9.0]:
		_trim(Vector3(x, 100, 0), Vector3(2.5, 2.5, 300), HOT.darkened(0.2), true)
	for n in 5:
		var s := from + 8 + n * 73.5
		for i in 10:
			if [n, i] in [[0, 1], [0, 2], [1, 7], [2, 2], [3, 6], [4, 2], [4, 7]]: # snapped off
				var stub := _corner(s, i, 6.0)
				var end := stub.lerp(_corner(s, i + 1, 6.0), 0.4)
				_solid(Piece.beam(_at * stub, _at * end, 11.0), FRAME)
				_show(Piece.beam(_at * end, _at * end.lerp(_corner(s, i + 1, 6.0), 0.05), 9.0), HOT, true)
				continue
			_solid(Piece.beam(_at * _corner(s, i, 6.0), _at * _corner(s, i + 1, 6.0), 12.0), _shade(FRAME.lightened(0.12)))
		if n < 4:
			for i: int in [[3, 8], [0, 5], [3, 5], [0, 8]][n]: # plates still attached
				var a := s + 5
				var b := s + 68
				_plate([a, a + _rng.randf_range(0, 14), b - _rng.randf_range(0, 20), b] as Array[float], i, (i + 1) % 10)
		_lamp(_corner(s, 0, 20.0) * Vector3(0, 0.95, 1), Color(1.0, 0.75, 0.4), 34.0, -1.0 if n % 2 else 0.0)
	for side: float in [-1.0, 1.0]: # stringers from rib to rib
		_solid(Piece.beam(_at * (_corner(from - 14, 2, 6.0) * Vector3(side, 1, 1)), _at * (_corner(to + 6, 2, 6.0) * Vector3(side, 1, 1)), 7.0), FRAME)


## A tall hall around the ship's burning heart.
func _reactor() -> void:
	_hull(1220, 1570, {1: [2, 6], 2: [1, 2, 6, 7], 3: [1, 2, 6, 7, 4], 4: [2, 6, 9], 5: [0]})
	var heart := _spot(1395)
	_solid(Piece.drum(_at * (heart + Vector3(0, -34, 0)), _at * heart, 15, 27, 10), CORE.lightened(0.45), true)
	_solid(Piece.drum(_at * heart, _at * (heart + Vector3(0, 34, 0)), 27, 15, 10), CORE.lightened(0.45), true)
	_lamp(heart, CORE, 115.0)
	_lamp(heart, Color(0.7, 1.0, 1.0), 55.0, 0.3)
	for up: float in [-1.0, 1.0]: # what holds the core
		_drum(heart + Vector3(0, up * 36, 0), heart + Vector3(0, up * 112, 0), 13, 30, DARK, 8)
		for ring: float in [46.0, 60.0, 74.0]:
			_show(Piece.drum(_at * (heart + Vector3(0, up * ring, 0)), _at * (heart + Vector3(0, up * (ring + 4), 0)), 22 + ring * 0.12, 22 + ring * 0.12, 10), CORE, true)
	for n in 12: # a broken ring around it
		if n in [2, 3, 8]:
			continue
		var turn := Basis(Vector3(0.25, 0, 0.1).normalized(), 0.2) * Basis(Vector3.UP, TAU * n / 12)
		_box(heart + turn * Vector3(46, 0, 0), Vector3(7, 9, 21), PLATING[1], turn)
		_trim(heart + turn * Vector3(41.6, 0, 0), Vector3(2, 4, 16), CORE, true, turn)
	for side: float in [-1.0, 1.0]:
		for z: float in [-125.0, 125.0]: # coolant towers in the corners
			_drum(heart + Vector3(side * 112, -78, z), heart + Vector3(side * 112, 66, z), 12, 12, Color(0.32, 0.42, 0.46), 8)
			for y: float in [-40.0, 0.0, 40.0]:
				_show(Piece.drum(_at * (heart + Vector3(side * 112, y, z)), _at * (heart + Vector3(side * 112, y + 3, z)), 13.5, 13.5, 8), CORE.darkened(0.2), true)
		_windows(1235, 1300, [0.3, 0.6, 0.85], side)
		_windows(1470, 1550, [0.3, 0.6, 0.85], side)
	_turret(Vector3(0, 123, -265), Vector3.UP, -0.5, 0.35)
	_turret(Vector3(0, -124, -280), Vector3.DOWN, 1.2, 0.3)
	# The stump the tower stood on
	_box(Vector3(0, 134, -520), Vector3(90, 26, 74), PLATING[1])
	_trim(Vector3(0, 148, -520), Vector3(80, 2, 64), HOT.darkened(0.25), true)
	_work_lights(1262, 1530, Color(0.75, 0.95, 1.0), [0, 9])
	_torn_decks(1250, 24)
	_torn_decks(1540, 24)


## The stern. The middle engine is blown clean through; one bell on each side is whole.
func _engines() -> void:
	_hull(1620, 1970, {2: [0], 3: [8, 5]})
	var z := -1000.0
	_bell(Vector3(0, 0, z + 30), 74, 118, 120, false)
	for side: float in [-1.0, 1.0]:
		var x := side * 222.0
		_drum(Vector3(x, -10, z + 330), Vector3(x, -10, z + 270), 34, 66, RED, 12)
		_drum(Vector3(x, -10, z + 270), Vector3(x, -10, z + 40), 66, 66, PLATING[2], 12)
		_drum(Vector3(x, -10, z + 190), Vector3(x, -10, z + 170), 71, 71, PLATING[0], 12)
		_drum(Vector3(x, -10, z + 100), Vector3(x, -10, z + 80), 71, 71, PLATING[0], 12)
		_bell(Vector3(x, -10, z + 40), 56, 84, 110, true)
		for dz: float in [90.0, 230.0]: # pylons
			_box(Vector3(side * 162, -6, z + dz), Vector3(56, 22, 60), PLATING[3])
		_windows(1650, 1940, [0.3, 0.7], side)
		# A tail fin
		var fin := PackedVector3Array([Vector3(side * 70, 100, z + 260), Vector3(side * 70, 100, z + 70), Vector3(side * 118, 232, z + 10), Vector3(side * 118, 232, z + 90)])
		for k in 4:
			fin[k] = _at * fin[k]
		_solid(Piece.plate(fin, _at.basis * Vector3(0.94, -0.34 * side, 0) * Vector3(1, 1, 1), 9.0), RED if side > 0 else PLATING[0])
		_lamp(Vector3(side * 118, 236, z + 40), Color(1.0, 0.2, 0.15), 24.0, 0.5)
	_work_lights(1660, 1940, Color(1.0, 0.72, 0.38), [0, 9, 2, 7])
	_torn_decks(1652, 24)


## An engine nozzle that opens toward the stern. A closed one still smoulders inside.
func _bell(throat: Vector3, narrow: float, wide: float, long: float, closed: bool) -> void:
	var sides := 12
	for ring in 2:
		var t0 := ring * 0.5
		var t1 := t0 + 0.5
		var r0 := lerpf(narrow, wide, sqrt(t0))
		var r1 := lerpf(narrow, wide, sqrt(t1))
		for i in sides:
			if not closed and ring == 1 and i in [2, 3, 7]: # bites out of the blown engine
				continue
			var a := Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0)
			var b := Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0)
			var near := throat + Vector3(0, 0, -long * t0)
			var far := throat + Vector3(0, 0, -long * t1)
			var over := PackedVector3Array([_at * (near + a * (r0 + 7)), _at * (near + b * (r0 + 7)), _at * (far + b * (r1 + 7)), _at * (far + a * (r1 + 7))])
			var under := PackedVector3Array([_at * (near + a * r0), _at * (near + b * r0), _at * (far + b * r1), _at * (far + a * r1)])
			_solid(Piece.between(over, under), _shade(DARK.lightened(0.10 + ring * 0.08)))
			if ring == 1 or not closed:
				_show(Piece.beam(over[3], over[2], 2.6), PLATING[0] if closed else HOT, not closed)
	if closed:
		_show(Piece.drum(_at * (throat + Vector3(0, 0, 2)), _at * (throat + Vector3(0, 0, -3)), narrow - 2, narrow - 2, 12), HOT.darkened(0.1), true)
		_show(Piece.drum(_at * (throat + Vector3(0, 0, -3)), _at * (throat + Vector3(0, 0, -5)), narrow * 0.55, narrow * 0.55, 12), Color(1.0, 0.75, 0.4), true)
		_lamp(throat + Vector3(0, 0, -12), HOT, 120.0, 0.2)


## The bridge, snapped off and floating above the middle. Its legs leave a way under it.
func _tower() -> void:
	for side: float in [-1.0, 1.0]: # two legs with a gap between them
		var foot := PackedVector3Array()
		var top := PackedVector3Array()
		for c: Vector2 in [Vector2(-22, -42), Vector2(22, -42), Vector2(22, 42), Vector2(-22, 42)]:
			foot.append(_at * Vector3(side * 88 + c.x, -110 + absf(c.y) * 0.4 * side, c.y * 1.25))
			top.append(_at * Vector3(side * 74 + c.x, 10, c.y))
		_solid(Piece.between(foot, top), PLATING[1])
		_show(Piece.plate(PackedVector3Array([foot[0], foot[1], foot[2], foot[3]]), _at.basis.y, 2.6), HOT, true)
		for y: float in [-70.0, -45.0, -20.0]:
			_trim(Vector3(side * 104, y, 0), Vector3(3, 3, 56), WINDOW, true, Basis(Vector3.BACK, side * 0.12))
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -0.6), Vector2(-0.6, -1), Vector2(0.6, -1), Vector2(1, -0.6), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(_at * Vector3(c.x * 112, 10, -c.y * 62))
		high.append(_at * Vector3(c.x * 86, 52, -c.y * 48))
	_solid(Piece.between(low, high), PLATING[0])
	_box(Vector3(0, 66, 4), Vector3(190, 28, 62), PLATING[2]) # the bridge itself, wider than the tower
	_box(Vector3(0, 86, -2), Vector3(110, 14, 46), PLATING[0])
	for z: float in [36.0, -28.0]:
		_trim(Vector3(0, 69, z), Vector3(168, 7, 2), WINDOW, true)
	for side: float in [-1.0, 1.0]:
		_trim(Vector3(side * 95.6, 69, 4), Vector3(2, 6, 46), WINDOW, true)
		_trim(Vector3(side * 60, 32, 53), Vector3(50, 3, 3), WINDOW, true)
		_drum(Vector3(side * 70, 80, 0), Vector3(side * 70, 100, 0), 4, 4, FRAME, 6)
		_drum(Vector3(side * 70, 100, 0), Vector3(side * 70, 112, 0), 20, 14, RED, 8) # sensor domes
	_mast(Vector3(0, 92, -8), 90)
	_mast(Vector3(28, 92, 6), 55)
	_mast(Vector3(-28, 92, 6), 55)


# Between the pieces --------------------------------------------------------------

func _cables(front: Transform3D, a: float, back: Transform3D, b: float) -> void:
	for i: int in [0, 2, 4, 7, 9]:
		var from := front * _corner(a - 30, i, 10.0)
		var to := back * _corner(b + 30, i + _rng.randi_range(-1, 1), 10.0)
		var sag := Vector3(_rng.randf_range(-1, 1), _rng.randf_range(-1, 1), 0) * 24.0 + from * Vector3(0.12, 0.16, 0)
		var last := from
		var cut := 8 if i % 3 else 4 # some have snapped
		for n in range(1, cut + 1):
			var t := n / 8.0
			var p := from.lerp(to, t) + sag * sin(t * PI)
			_show(Piece.beam(last, p, 2.0), DARK)
			last = p
		if cut < 8:
			_a.add_beacon(last, Color(0.6, 0.85, 1.0), 20.0, -1.0)


## Torn plates, beams and cargo around the breaks, the same on both sides of the ship.
func _debris() -> void:
	var n := 0
	var tries := 0
	while n < 54 and tries < 600:
		tries += 1
		var out := _rng.randf_range(0.0, 1.0)
		var z: float = [595.0, 170.0, -190.0, -600.0][n % 4] + _rng.randfn() * 50.0
		var angle := _rng.randf_range(-1.4, 1.4)
		var p := Vector3(cos(angle), sin(angle), 0) * lerpf(185.0, 430.0, out * out) + Vector3(0, 0, z)
		var turn := Basis.from_euler(Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU)
		var size := _rng.randf_range(14, 40)
		if not _open(p, size + 14.0) or not _open(p * Vector3(-1, 1, 1), size + 14.0):
			continue
		n += 1
		for side: float in [-1.0, 1.0]:
			var at := p * Vector3(side, 1, 1)
			match n % 3:
				0:
					_solid(Piece.beam(at - turn.x * size, at + turn.x * size, 6.0), FRAME)
				1:
					var outline := PackedVector3Array()
					for k in 5:
						outline.append(at + (turn.x * cos(TAU * k / 5) + turn.z * sin(TAU * k / 5)) * size * (0.6 + 0.4 * float((k * 3 + n) % 5) / 4.0))
					_solid(Piece.plate(outline, turn.y, 6.0), _shade(PLATING[n % 5]))
					_show(Piece.beam(outline[0], outline[1], 2.2), HOT, true)
				2:
					_solid(Piece.box(at, turn, Vector3(0.9, 0.5, 0.6) * size), [RED, PLATING[2], Color(0.85, 0.62, 0.15)][n % 9 / 3])
	for k in 260: # crumbs, too small to matter
		var p := Vector3(_rng.randfn() * 150, _rng.randfn() * 110, [595.0, 170.0, -190.0, -600.0][k % 4] + _rng.randfn() * 45)
		var turn := Basis.from_euler(Vector3(_rng.randf(), _rng.randf(), _rng.randf()) * TAU)
		_show(Piece.box(p, turn, Vector3(_rng.randf_range(1, 5), 0.8, _rng.randf_range(1, 4))), _shade(PLATING[k % 5]))


## Whether a place keeps `room` metres from the race course, the starts and everything solid.
func _open(p: Vector3, room: float) -> bool:
	for i in _a.gates.size():
		if Geometry3D.get_closest_point_to_segment(p, _a.gates[i].origin, _a.gates[(i + 1) % _a.gates.size()].origin).distance_to(p) < room + 20.0:
			return false
	if absf(p.y) < room + 10.0 and absf(p.z + 20.0) < room + 30.0:
		return false # the opening line of fire
	return _a.pieces.all(func(q: Piece) -> bool: return q.middle.distance_to(p) > q.reach + room or q.gap(p).w > room)
