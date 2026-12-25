class_name Clockwork
extends RefCounted
## The map CLOCKWORK: a station of rings that turn around a reactor, like the works of a
## watch. Outward from the core: two rings that tumble, a wall of shutters, and the great
## ring, a hollow gear that drives four smaller ones. Clock faces with hands lie above and
## below. Nothing that turns ever reaches into the space of another part, except the teeth.
##
## Everything is built twice, the second time mirrored through the middle of the map. Turning
## keeps that true, so both sides have the same cover at every moment.

const TURN := 0.045 ## radians per second of the great ring; the rest is geared to it
const INNER := 420.0 ## how far out the two tumbling rings are
const OUTER := 730.0
const SHUTTERS := 930.0
const NEAR := 1060.0 ## the great ring, from its inner to its outer wall
const FAR := 1194.0
const TALL := 64.0 ## half its height
const WALL := 8.0
const TEETH := 96
const TOOTH := 32.0 ## how far each sticks out
const GEAR := 284.5 ## a small gear, without its teeth
const GEAR_TEETH := 24
const GEARS := FAR + TOOTH + GEAR + 4.5 ## how far out they stand
const FACE := 1080.0 ## height of the clock faces
const FACE_WIDE := 1340.0

const BRASS := Color(0.82, 0.65, 0.38)
const COPPER := Color(0.72, 0.47, 0.34)
const IVORY := Color(0.86, 0.83, 0.75)
const STEEL := Color(0.53, 0.56, 0.60)
const DARK := Color(0.28, 0.29, 0.32)
const WARM := Color(1.0, 0.80, 0.46)
const CORE := Color(0.45, 0.95, 1.0)
const RED := Color(1.0, 0.26, 0.16)


## Turns about its own Y axis while that tips over about another.
class Tumble extends MapMover:
	var axis := Vector3.RIGHT
	var rate := 0.0
	var phase := 0.0
	var roll := 0.0 ## radians per second about its own axis

	func pose(time: float) -> Transform3D:
		return Transform3D(Basis(axis, fposmod(phase + rate * time, TAU)) * Basis(Vector3.UP, fposmod(roll * time, TAU)), Vector3.ZERO)


var _a: Arena
var _m: MapMover ## what is being built, or null for what stands still
var _side := 1.0 ## -1 while building the mirrored half
var _rng := RandomNumberGenerator.new()


static func build(a: Arena) -> void:
	Clockwork.new()._build(a)


func _build(a: Arena) -> void:
	_a = a
	Maps.face_off(a, Vector3(0, 420, 1180), Vector3(0, -420, -1180))
	_twice(_reactor)
	_twice(_frame)
	_twice(_clock_face)
	_tumbling(INNER, 11.0, 23.0, 24, Vector3(1, 0, 0.25), 0.14, -0.04)
	_tumbling(OUTER, 13.0, 30.0, 32, Vector3(-0.35, 0, 1), -0.09, 0.035)
	_turning(Vector3.ZERO, -TURN * 1.5, _shutters)
	_turning(Vector3.ZERO, TURN, _great_ring)
	for n in 4:
		_turning(_round(PI / 4 + n * PI / 2, GEARS), -TURN * TEETH / GEAR_TEETH, _gear)
	for end: float in [1.0, -1.0]:
		_hand(Vector3(0, (FACE + 84.0) * end, 0), end, 800.0, 50.0, TURN * 0.6)
		_hand(Vector3(0, (FACE + 156.0) * end, 0), end, 1260.0, 38.0, -TURN * 1.5)
	a.add_gates([ # over the top, down through a gear, in past the outer ring and out below
		Vector3(0, 150, 1390), Vector3(0, 330, 1090), Vector3(0, 520, 800), Vector3(0, 880, 0), Vector3(0, 520, -800), Vector3(0, 330, -1150),
		_round(PI * 1.25, GEARS + 150.0, 330), _round(PI * 1.25, GEARS + 150.0), _round(PI * 1.25, GEARS + 150.0, -330), Vector3(-1000, -500, 0),
		Vector3(-410, -410, 0), Vector3(-290, -290, 410), Vector3(0, -500, 1000), Vector3(150, -330, 1340),
	], {3: Vector3.FORWARD, 6: Vector3.DOWN, 7: Vector3.DOWN, 8: Vector3.DOWN})
	a.clearings = [Vector4(0, 0, 0, 1880.0)]
	a.scatter_rocks(88, 60, 14.0, 110.0, 0.4, 1900.0)


# Helpers -----------------------------------------------------------------------

func _twice(half: Callable) -> void:
	for side: float in [1.0, -1.0]:
		_side = side
		_rng.seed = 88
		half.call()
	_side = 1.0


## Something that turns about the vertical through `at`.
func _turning(at: Vector3, rate: float, half: Callable) -> void:
	var spin := MapMover.Spin.new()
	spin.at = Transform3D(Basis.IDENTITY, at)
	spin.rate = rate
	_m = spin
	_twice(half)
	_finish()


func _finish() -> void:
	_m.measure()
	_m.reach += _m.hub.length() # its middle is what stays in place
	_m.hub = Vector3.ZERO
	_m.top_speed = 0.0
	_a.movers.append(_m)
	_m = null


static func _round(angle: float, r: float, y := 0.0) -> Vector3:
	return Vector3(cos(angle) * r, y, sin(angle) * r)


func _solid(p: Piece, color: Color, lit := false) -> void:
	(_m.solids.pieces if _m else _a.pieces).append(p.painted(color, lit))


func _show(p: Piece, color: Color, lit := false) -> void:
	(_m.decor if _m else _a.decor).append(p.painted(color, lit))


## A stretch of a ring lying flat: from `near` to `far` out, `low` to `high`, between two angles.
## With `margin` it stops short of both ends, but lies flush with a stretch that doesn't.
func _arc(near: float, far: float, low: float, high: float, from: float, to: float, margin := Vector2.ZERO) -> Piece:
	var under := PackedVector3Array()
	var over := PackedVector3Array()
	for p: Vector2 in [Vector2(from, near), Vector2(to, near), Vector2(to, far), Vector2(from, far)]:
		var at := _round(p.x, p.y)
		if margin != Vector2.ZERO:
			at = at.lerp(_round(from + to - p.x, p.y), margin.x if p.x == from else margin.y)
		under.append((at + Vector3(0, low, 0)) * _side)
		over.append((at + Vector3(0, high, 0)) * _side)
	return Piece.between(under, over)


## A box at a place on such a ring, its Z axis pointing outward.
func _block(angle: float, r: float, y: float, size: Vector3) -> Piece:
	return Piece.box(_round(angle, r, y) * _side, Basis(Vector3.UP, PI / 2 - angle), size)


func _beam(a: Vector3, b: Vector3, width: float) -> Piece:
	return Piece.beam(a * _side, b * _side, width)


func _drum(a: Vector3, b: Vector3, ra: float, rb: float, sides := 10) -> Piece:
	return Piece.drum(a * _side, b * _side, ra, rb, sides)


func _lamp(at: Vector3, color: Color, size: float, rate := 0.0) -> void:
	if _m:
		_m.add_beacon(at * _side, color, size, rate)
	else:
		_a.add_beacon(at * _side, color, size, rate)


func _shade(color: Color, most := 0.06) -> Color:
	var f := 1.0 + _rng.randf_range(-most, most)
	return Color(color.r * f, color.g * f, color.b * f)


# What stands still ---------------------------------------------------------------

## Half of the core: a glowing drum in a cage. Light runs from it to the clock faces.
func _reactor() -> void:
	_solid(_drum(Vector3.ZERO, Vector3(0, 66, 0), 90.0, 66.0, 12), CORE, true)
	_solid(_drum(Vector3(0, 66, 0), Vector3(0, 96, 0), 82.0, 46.0, 12), BRASS)
	_solid(_drum(Vector3(0, 96, 0), Vector3(0, 158, 0), 22.0, 8.0), STEEL)
	_show(_drum(Vector3(0, 74, 0), Vector3(0, 81, 0), 84.0, 77.0, 12), WARM, true)
	for n in 6:
		var a := TAU * n / 6 + 0.2
		_solid(_beam(_round(a, 70, 86), _round(a, 160, 42), 9.0), IVORY)
		_solid(_beam(_round(a, 160, 46), _round(a, 160, -2), 9.0), BRASS)
		_show(_block(a, 165, 20, Vector3(4, 34, 3)), CORE, true)
	if _side > 0.0:
		for n in 12:
			_solid(_arc(155, 166, -4, 4, TAU * n / 12, TAU * (n + 1) / 12), COPPER)
		_lamp(Vector3.ZERO, CORE, 480.0)
	for n in 13: # the beam, in dashes
		var y := 172.0 + n * 62.0
		_show(_drum(Vector3(0, y, 0), Vector3(0, y + 40, 0), 3.2, 3.2, 6), CORE, true)


## Four arches from the clock faces to the axles of the small gears.
func _frame() -> void:
	const PARTS := 13
	for n in 4:
		var a := PI / 4 + n * PI / 2
		var last := Vector3.ZERO
		for k in PARTS + 1:
			var t := lerpf(0.10, 1.40, float(k) / PARTS)
			var p := _round(a, sin(t) / sin(1.40) * GEARS, cos(t) * FACE * 0.97)
			if k > 0:
				_solid(_beam(last, p, 20.0 if k % 2 else 17.0), _shade(IVORY if k % 2 else STEEL))
				_show(_beam(last.lerp(p, 0.1) + Vector3(0, 9.5, 0), last.lerp(p, 0.9) + Vector3(0, 9.5, 0), 6.0), WARM if k % 3 == 0 else BRASS, k % 3 == 0)
			if k % 3 == 1:
				_lamp(p + Vector3(0, 20, 0), WARM, 22.0)
			last = p
		# The bearing that holds the axle
		_solid(_drum(last + Vector3(0, 16, 0), Vector3(last.x, 48, last.z), 36.0, 28.0), STEEL)
		_show(_drum(last + Vector3(0, -8, 0), last + Vector3(0, -2, 0), 35.8, 35.0), WARM, true)
		_solid(_drum(last + Vector3(0, 16, 0), last + Vector3(0, 44, 0), 26.0, 12.0), BRASS)
		_lamp(last + Vector3(0, 54, 0), RED, 34.0, 0.4)


## A dial with twelve hours round the axle of the hands.
func _clock_face() -> void:
	_solid(_drum(Vector3(0, FACE - 60, 0), Vector3(0, FACE + 40, 0), 92.0, 70.0, 12), STEEL)
	_solid(_drum(Vector3(0, FACE - 84, 0), Vector3(0, FACE - 60, 0), 40.0, 92.0, 12), BRASS)
	_show(_drum(Vector3(0, FACE - 88, 0), Vector3(0, FACE - 83, 0), 30.0, 38.0, 12), CORE, true)
	_solid(_drum(Vector3(0, FACE + 40, 0), Vector3(0, FACE + 206, 0), 20.0, 20.0), DARK)
	_solid(_drum(Vector3(0, FACE + 206, 0), Vector3(0, FACE + 236, 0), 34.0, 10.0), BRASS)
	_lamp(Vector3(0, FACE + 246, 0), RED, 46.0, 0.4)
	for n in 64:
		_solid(_arc(FACE_WIDE - 9, FACE_WIDE + 9, FACE - 7, FACE + 7, TAU * n / 64, TAU * (n + 1) / 64), _shade(BRASS if n % 4 else COPPER))
	for n in 4:
		var a := PI / 4 + n * PI / 2
		_solid(_beam(_round(a, 70, FACE), _round(a, FACE_WIDE - 8, FACE), 13.0), STEEL)
	for n in 12:
		var a := TAU * n / 12
		var big := n % 3 == 0
		_solid(_block(a, FACE_WIDE - (78 if big else 54), FACE, Vector3(38 if big else 20, 13, 140 if big else 88)), IVORY)
		_show(_block(a, FACE_WIDE - (78 if big else 54), FACE, Vector3(22 if big else 9, 15.5, 118 if big else 70)), WARM if big else CORE, true)
		_lamp(_round(a, FACE_WIDE + 16, FACE), WARM, 30.0 if big else 16.0)


# What moves ----------------------------------------------------------------------

## A ring that tips over and over, with two openings opposite each other.
func _tumbling(r: float, deep: float, half: float, parts: int, axis: Vector3, rate: float, roll: float) -> void:
	var m := Tumble.new()
	m.axis = axis.normalized()
	m.rate = rate
	m.roll = roll
	m.phase = 0.9 if rate > 0.0 else 0.5
	_m = m
	_twice(func() -> void:
		var step := TAU / parts
		var open := parts / 8
		for n in parts / 2 - open:
			var a := n * step
			_solid(_arc(r - deep, r + deep, -half, half, a, a + step), _shade(BRASS if n % 2 else IVORY))
			_show(_arc(r - deep - 1.2, r - deep, -half * 0.35, half * 0.35, a, a + step, Vector2.ONE * 0.12), CORE, true)
			_show(_arc(r + deep, r + deep + 2.0, -half * 0.8, -half * 0.5, a, a + step), DARK)
			_show(_arc(r + deep, r + deep + 2.0, half * 0.5, half * 0.8, a, a + step), DARK)
			for edge: float in [-1.0, 1.0]: # raised rims
				_solid(_arc(r - deep - 3, r + deep + 3, half * edge - 3, half * edge + 3, a, a + step), COPPER if n % 2 else STEEL)
			if n % 3 == 1:
				_solid(_block(a + step * 0.5, r + deep + 4, 0, Vector3(half * 0.9, half * 0.7, 12)), STEEL)
				_show(_block(a + step * 0.5, r + deep + 10.5, 0, Vector3(half * 0.6, 5, 1.5)), WARM, true)
		for end: float in [0.0, (parts / 2 - open) * step]: # both ends of the opening
			_solid(_arc(r - deep - 7, r + deep + 7, -half - 7, half + 7, end - 5.0 / r, end + 5.0 / r), COPPER)
			for y: float in [-1.0, 1.0]:
				_lamp(_round(end, r, y * (half + 12)), RED, 26.0, 0.7))
	_finish()


## Curved plates that slide past the openings of the great ring.
func _shutters() -> void:
	for n in 3:
		for k in 4:
			var a := n * TAU / 6 + k * 0.09
			_solid(_arc(SHUTTERS - 4, SHUTTERS + 4, -70, 70, a, a + 0.09), _shade(STEEL if k % 2 else COPPER))
			_show(_arc(SHUTTERS - 5.5, SHUTTERS + 5.5, -48, -40, a, a + 0.09, Vector2.ONE * 0.15), BRASS)
			_show(_arc(SHUTTERS - 5.5, SHUTTERS + 5.5, 40, 48, a, a + 0.09, Vector2.ONE * 0.15), BRASS)
			_show(_arc(SHUTTERS - 5, SHUTTERS + 5, -4, 4, a, a + 0.09, Vector2.ONE * 0.23), WARM, true)
		for end: float in [0.0, 0.36]:
			_solid(_block(n * TAU / 6 + end, SHUTTERS, 0, Vector3(10, 156, 17)), IVORY)
			_lamp(_round(n * TAU / 6 + end, SHUTTERS, 84), RED, 18.0, 0.7)
	for n in 32: # they hang on two thin hoops
		var a := TAU * n / 64
		for y: float in [-75.0, 75.0]:
			_solid(_arc(SHUTTERS - 5, SHUTTERS + 5, y - 4, y + 4, a, a + TAU / 64), BRASS)


## Half of the great ring: a tunnel that can be flown through, open in places.
func _great_ring() -> void:
	const PARTS := 48
	var step := TAU / PARTS
	const MIDDLE := (NEAR + FAR) / 2
	for n in PARTS / 2:
		var a := n * step
		var b := a + step
		var out := n % 8 in [1, 2, 3] # open toward the middle
		var up := n % 8 in [5, 6, 7] # open above; the mirrored half is open below
		_solid(_arc(FAR - WALL, FAR, 2 - TALL, TALL - 2, a, b), _shade(BRASS if n % 2 else COPPER))
		if not out:
			_solid(_arc(NEAR, NEAR + WALL, 2 - TALL, TALL - 2, a, b), _shade(IVORY))
			for y: float in [-26.0, 0.0, 26.0]: # rows of windows
				_show(_arc(NEAR - 1.4, NEAR, y - 4, y + 4, a, b, Vector2(_rng.randf_range(0.06, 0.3), _rng.randf_range(0.06, 0.4))), WARM if _rng.randf() < 0.75 else DARK, true)
		if not up:
			_solid(_arc(NEAR + 2, FAR - 2, TALL - WALL, TALL, a, b), _shade(STEEL))
			_show(_arc(NEAR + 56, NEAR + 78, TALL - WALL - 1.5, TALL - WALL, a, b, Vector2.ONE * 0.15), WARM, true)
			_show(_arc(NEAR + 28, NEAR + 36, TALL, TALL + 3.5, a, b), COPPER)
			_show(_arc(FAR - 36, FAR - 28, TALL, TALL + 3.5, a, b), COPPER)
			if n % 4 == 0: # domes and tanks on the roof
				_solid(_drum(_round(a + step * 0.5, MIDDLE, TALL), _round(a + step * 0.5, MIDDLE, TALL + 20), 26.0, 15.0), IVORY)
				_show(_drum(_round(a + step * 0.5, MIDDLE, TALL + 20), _round(a + step * 0.5, MIDDLE, TALL + 25), 13.0, 9.0), CORE, true)
		if not (n + 4) % 8 in [5, 6, 7]:
			_solid(_arc(NEAR + 2, FAR - 2, -TALL, WALL - TALL, a, b), _shade(STEEL))
		# A frame at every joint
		for part: Array in [[NEAR - 3, NEAR + 12, -TALL - 5, TALL + 5], [FAR - 12, FAR + 3, -TALL - 5, TALL + 5], [NEAR, FAR, TALL - 11, TALL + 5], [NEAR, FAR, -TALL - 5, 11 - TALL]]:
			_solid(_arc(part[0], part[1], part[2], part[3], a - 0.004, a + 0.004), IVORY if n % 4 else BRASS)
		if out or up:
			for end: float in ([0.0, 3.0] if n % 8 in [1, 5] else []):
				var at := _round(a + end * step, NEAR - 8, 0) if out else _round(a + end * step, MIDDLE, TALL + 10)
				_lamp(at, Color(0.45, 1.0, 0.6), 26.0, 0.8)
		if n % 2 == 0:
			_lamp(_round(a, FAR - 22, 0), WARM, 30.0)
	for n in TEETH / 2:
		var a := TAU * n / TEETH
		_solid(_tooth(a, FAR - 2, FAR + TOOTH, 40.0, 26.0, TALL - 26), BRASS if n % 2 else COPPER)


## Half of a small gear, with holes to fly through.
func _gear() -> void:
	for n in GEAR_TEETH / 2:
		var a := TAU * (n + 0.5) / GEAR_TEETH
		_solid(_tooth(a, GEAR - 2, GEAR + TOOTH, 38.0, 24.0, TALL - 32), COPPER if n % 2 else BRASS)
		var b := TAU * n / GEAR_TEETH
		_solid(_arc(GEAR - 22, GEAR, 28 - TALL, TALL - 28, b, b + TAU / GEAR_TEETH), _shade(BRASS))
		_show(_arc(GEAR - 23, GEAR - 22, -6, 6, b, b + TAU / GEAR_TEETH, Vector2.ONE * 0.13), WARM, true)
		_show(_arc(GEAR - 16, GEAR - 7, TALL - 28, TALL - 26, b, b + TAU / GEAR_TEETH), DARK)
	for n in 2: # four spokes in all
		var a := n * PI / 2
		_solid(_beam(_round(a, 30), _round(a, GEAR - 20), 15.0), IVORY)
		_show(_beam(_round(a, 50, 7.5), _round(a, GEAR - 30, 7.5), 4.0), COPPER)
	_solid(_drum(Vector3.ZERO, Vector3(0, 40, 0), 42.0, 32.0, 12), STEEL)
	_show(_drum(Vector3(0, 6, 0), Vector3(0, 12, 0), 42.8, 41.5, 12), WARM, true)


## Wider at its foot than at its tip.
func _tooth(angle: float, near: float, far: float, foot: float, tip: float, half: float) -> Piece:
	var out := _round(angle, 1.0)
	var side := out.cross(Vector3.UP)
	var under := PackedVector3Array()
	var over := PackedVector3Array()
	for p: Vector2 in [Vector2(near, -foot), Vector2(near, foot), Vector2(far, tip), Vector2(far, -tip)]:
		var at := out * p.x + side * p.y * 0.5
		under.append((at + Vector3.DOWN * half) * _side)
		over.append((at + Vector3.UP * half) * _side)
	return Piece.between(under, over)


## A hand of the clock at one end of the axle.
func _hand(at: Vector3, end: float, length: float, wide: float, rate: float) -> void:
	var spin := MapMover.Spin.new()
	spin.at = Transform3D(Basis.IDENTITY, at)
	spin.rate = rate
	_m = spin
	_side = end
	var tall := 20.0
	_solid(_drum(Vector3(0, -24, 0), Vector3(0, 24, 0), 46.0, 46.0, 12), BRASS)
	var outline := func(near: float, far: float, a: float, b: float) -> Piece:
		var under := PackedVector3Array()
		var over := PackedVector3Array()
		for p: Vector2 in [Vector2(near, -a), Vector2(near, a), Vector2(far, b), Vector2(far, -b)]:
			under.append(Vector3(p.x, -tall * 0.5, p.y * 0.5) * _side)
			over.append(Vector3(p.x, tall * 0.5, p.y * 0.5) * _side)
		return Piece.between(under, over)
	_solid(outline.call(-150.0, -30.0, wide * 1.5, wide * 0.7), COPPER)
	_solid(outline.call(30.0, length * 0.62, wide * 0.7, wide * 0.5), IVORY)
	_solid(outline.call(length * 0.62, length * 0.74, wide * 0.5, wide * 1.7), BRASS)
	_solid(outline.call(length * 0.74, length, wide * 1.7, 5.0), BRASS)
	tall = 23.0
	_show(outline.call(60.0, length * 0.6, wide * 0.24, wide * 0.16), CORE, true)
	_show(outline.call(length * 0.70, length * 0.9, wide * 0.7, 6.0), CORE, true)
	_lamp(Vector3(length + 6, 0, 0), RED, 40.0, 0.7)
	_side = 1.0
	_finish()
