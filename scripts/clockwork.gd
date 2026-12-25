class_name Clockwork
extends RefCounted
## The map CLOCKWORK: a station of rings that turn around a reactor, like the works of a
## watch. Outward from the core: two rings that tumble, a wall of shutters, and the great
## ring, a hollow gear that drives four smaller ones. Clock faces with hands lie above and
## below. Nothing that turns ever reaches into the space of another part, except the teeth.
##
## Everything is built twice, the second time mirrored through the middle of the map. Turning
## keeps that true, so both sides have the same cover at every moment.

const TURN := 0.06 ## radians per second of the great ring; the rest is geared to it
const INNER := 250.0 ## how far out the two tumbling rings are
const OUTER := 435.0
const SHUTTERS := 562.0
const NEAR := 648.0 ## the great ring, from its inner to its outer wall
const FAR := 792.0
const TALL := 62.0 ## half its height
const WALL := 12.0
const TEETH := 64
const TOOTH := 32.0 ## how far each sticks out
const GEAR := 184.0 ## a small gear, without its teeth
const GEAR_TEETH := 16
const GEARS := FAR + TOOTH + GEAR + 4.5 ## how far out they stand
const FACE := 700.0 ## height of the clock faces
const FACE_WIDE := 860.0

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
	Maps.face_off(a, Vector3(0, 330, 1030), Vector3(0, -330, -1030))
	_twice(_reactor)
	_twice(_frame)
	_twice(_clock_face)
	_tumbling(INNER, 18.0, 30.0, 16, Vector3(1, 0, 0.25), 0.19, -0.05)
	_tumbling(OUTER, 22.0, 40.0, 24, Vector3(-0.35, 0, 1), -0.12, 0.05)
	_turning(Vector3.ZERO, -TURN * 1.5, _shutters)
	_turning(Vector3.ZERO, TURN, _great_ring)
	for n in 4:
		_turning(_round(PI / 4 + n * PI / 2, GEARS), -TURN * TEETH / GEAR_TEETH, _gear)
	for end: float in [1.0, -1.0]:
		_hand(Vector3(0, (FACE + 84.0) * end, 0), end, 500.0, 62.0, TURN * 0.6)
		_hand(Vector3(0, (FACE + 156.0) * end, 0), end, 800.0, 44.0, -TURN * 1.5)
	a.add_gates([ # over the top, down through a gear, in past the outer ring and out below
		Vector3(0, 40, 1290), Vector3(0, 230, 930), Vector3(0, 330, 560), Vector3(0, 580, 0), Vector3(0, 330, -560), Vector3(0, 230, -930),
		_round(PI * 1.25, GEARS + 98.0, 230), _round(PI * 1.25, GEARS + 98.0), _round(PI * 1.25, GEARS + 98.0, -230), Vector3(-700, -330, 0),
		Vector3(-240, -240, 0), Vector3(-170, -170, 240), Vector3(0, -330, 640), Vector3(120, -230, 1010),
	], {3: Vector3.FORWARD, 6: Vector3.DOWN, 7: Vector3.DOWN, 8: Vector3.DOWN})
	a.clearings = [Vector4(0, 0, 0, 1330.0)]
	a.scatter_rocks(88, 80, 14.0, 130.0, 0.4, 1350.0)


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
	_solid(_drum(Vector3.ZERO, Vector3(0, 46, 0), 62.0, 46.0, 12), CORE, true)
	_solid(_drum(Vector3(0, 46, 0), Vector3(0, 72, 0), 58.0, 34.0, 12), BRASS)
	_solid(_drum(Vector3(0, 72, 0), Vector3(0, 112, 0), 20.0, 8.0), STEEL)
	_show(_drum(Vector3(0, 54, 0), Vector3(0, 60, 0), 60.0, 55.0, 12), WARM, true)
	for n in 6:
		var a := TAU * n / 6 + 0.2
		_solid(_beam(_round(a, 50, 62), _round(a, 104, 30), 11.0), IVORY)
		_solid(_beam(_round(a, 104, 34), _round(a, 104, -2), 11.0), BRASS)
		_show(_block(a, 110, 14, Vector3(5, 24, 3)), CORE, true)
	if _side > 0.0:
		for n in 12:
			_solid(_arc(98, 112, -5, 5, TAU * n / 12, TAU * (n + 1) / 12), COPPER)
		_lamp(Vector3.ZERO, CORE, 330.0)
	for n in 9: # the beam, in dashes
		var y := 124.0 + n * 58.0
		_show(_drum(Vector3(0, y, 0), Vector3(0, y + 40, 0), 3.2, 3.2, 6), CORE, true)


## Four arches from the clock faces to the axles of the small gears.
func _frame() -> void:
	const PARTS := 9
	for n in 4:
		var a := PI / 4 + n * PI / 2
		var last := Vector3.ZERO
		for k in PARTS + 1:
			var t := lerpf(0.10, 1.40, float(k) / PARTS)
			var p := _round(a, sin(t) / sin(1.40) * GEARS, cos(t) * FACE * 0.97)
			if k > 0:
				_solid(_beam(last, p, 24.0 if k % 2 else 21.0), _shade(IVORY if k % 2 else STEEL))
				_show(_beam(last.lerp(p, 0.1) + Vector3(0, 11, 0), last.lerp(p, 0.9) + Vector3(0, 11, 0), 6.0), WARM if k % 3 == 0 else BRASS, k % 3 == 0)
			if k % 3 == 1:
				_lamp(p + Vector3(0, 20, 0), WARM, 22.0)
			last = p
		# The bearing that holds the axle
		_solid(_drum(last + Vector3(0, 16, 0), Vector3(last.x, 48, last.z), 44.0, 34.0), STEEL)
		_show(_drum(last + Vector3(0, -8, 0), last + Vector3(0, -2, 0), 44.0, 43.0), WARM, true)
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
	for n in 48:
		_solid(_arc(FACE_WIDE - 11, FACE_WIDE + 11, FACE - 9, FACE + 9, TAU * n / 48, TAU * (n + 1) / 48), _shade(BRASS if n % 4 else COPPER))
	for n in 4:
		var a := PI / 4 + n * PI / 2
		_solid(_beam(_round(a, 70, FACE), _round(a, FACE_WIDE - 8, FACE), 16.0), STEEL)
	for n in 12:
		var a := TAU * n / 12
		var big := n % 3 == 0
		_solid(_block(a, FACE_WIDE - (56 if big else 38), FACE, Vector3(38 if big else 20, 16, 92 if big else 56)), IVORY)
		_show(_block(a, FACE_WIDE - (56 if big else 38), FACE, Vector3(22 if big else 9, 18.5, 74 if big else 42)), WARM if big else CORE, true)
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
				_solid(_arc(r - deep - 5, r + deep + 5, half * edge - 4, half * edge + 4, a, a + step), COPPER if n % 2 else STEEL)
			if n % 3 == 1:
				_solid(_block(a + step * 0.5, r + deep + 4, 0, Vector3(half * 0.9, half * 0.7, 12)), STEEL)
				_show(_block(a + step * 0.5, r + deep + 10.5, 0, Vector3(half * 0.6, 5, 1.5)), WARM, true)
		for end: float in [0.0, (parts / 2 - open) * step]: # both ends of the opening
			_solid(_arc(r - deep - 9, r + deep + 9, -half - 9, half + 9, end - 0.022, end + 0.022), COPPER)
			for y: float in [-1.0, 1.0]:
				_lamp(_round(end, r, y * (half + 12)), RED, 26.0, 0.7))
	_finish()


## Curved plates that slide past the openings of the great ring.
func _shutters() -> void:
	for n in 3:
		for k in 4:
			var a := n * TAU / 6 + k * 0.13
			_solid(_arc(SHUTTERS - 6, SHUTTERS + 6, -82, 82, a, a + 0.13), _shade(STEEL if k % 2 else COPPER))
			_show(_arc(SHUTTERS - 8, SHUTTERS + 8, -56, -46, a, a + 0.13, Vector2.ONE * 0.15), BRASS)
			_show(_arc(SHUTTERS - 8, SHUTTERS + 8, 46, 56, a, a + 0.13, Vector2.ONE * 0.15), BRASS)
			_show(_arc(SHUTTERS - 7.5, SHUTTERS + 7.5, -4, 4, a, a + 0.13, Vector2.ONE * 0.23), WARM, true)
		for end: float in [0.0, 0.52]:
			_solid(_block(n * TAU / 6 + end, SHUTTERS, 0, Vector3(14, 184, 24)), IVORY)
			_lamp(_round(n * TAU / 6 + end, SHUTTERS, 98), RED, 18.0, 0.7)
	for n in 24: # they hang on two thin hoops
		var a := TAU * n / 48
		for y: float in [-88.0, 88.0]:
			_solid(_arc(SHUTTERS - 7, SHUTTERS + 7, y - 5, y + 5, a, a + TAU / 48), BRASS)


## Half of the great ring: a tunnel that can be flown through, open in places.
func _great_ring() -> void:
	const PARTS := 32
	var step := TAU / PARTS
	for n in PARTS / 2:
		var a := n * step
		var b := a + step
		var out := n % 8 in [2, 3] # open toward the middle
		var up := n % 8 in [5, 6] # open above; the mirrored half is open below
		_solid(_arc(FAR - WALL, FAR, 2 - TALL, TALL - 2, a, b), _shade(BRASS if n % 2 else COPPER))
		if not out:
			_solid(_arc(NEAR, NEAR + WALL, 2 - TALL, TALL - 2, a, b), _shade(IVORY))
			for y: float in [-26.0, 0.0, 26.0]: # rows of windows
				_show(_arc(NEAR - 1.4, NEAR, y - 4, y + 4, a, b, Vector2(_rng.randf_range(0.06, 0.3), _rng.randf_range(0.06, 0.4))), WARM if _rng.randf() < 0.75 else DARK, true)
		if not up:
			_solid(_arc(NEAR + 2, FAR - 2, TALL - WALL, TALL, a, b), _shade(STEEL))
			_show(_arc(NEAR + 58, NEAR + 86, TALL - WALL - 1.5, TALL - WALL, a, b, Vector2.ONE * 0.15), WARM, true)
			_show(_arc(NEAR + 30, NEAR + 40, TALL, TALL + 3.5, a, b), COPPER)
			_show(_arc(FAR - 40, FAR - 30, TALL, TALL + 3.5, a, b), COPPER)
			if n % 4 == 0: # domes and tanks on the roof
				_solid(_drum(_round(a + step * 0.5, 720, TALL), _round(a + step * 0.5, 720, TALL + 20), 26.0, 15.0), IVORY)
				_show(_drum(_round(a + step * 0.5, 720, TALL + 20), _round(a + step * 0.5, 720, TALL + 25), 13.0, 9.0), CORE, true)
		if not (n + 4) % 8 in [5, 6]:
			_solid(_arc(NEAR + 2, FAR - 2, -TALL, WALL - TALL, a, b), _shade(STEEL))
		# A frame at every joint
		for part: Array in [[NEAR - 4, NEAR + 18, -TALL - 5, TALL + 5], [FAR - 18, FAR + 4, -TALL - 5, TALL + 5], [NEAR, FAR, TALL - 16, TALL + 5], [NEAR, FAR, -TALL - 5, 16 - TALL]]:
			_solid(_arc(part[0], part[1], part[2], part[3], a - 0.007, a + 0.007), IVORY if n % 4 else BRASS)
		if out or up:
			for end: float in ([0.0, 2.0] if n % 8 in [2, 5] else []):
				var at := _round(a + end * step, NEAR - 8, 0) if out else _round(a + end * step, 720, TALL + 10)
				_lamp(at, Color(0.45, 1.0, 0.6), 26.0, 0.8)
		if n % 2 == 0:
			_lamp(_round(a, FAR - 22, 0), WARM, 30.0)
	for n in TEETH / 2:
		var a := TAU * n / TEETH
		_solid(_tooth(a, FAR - 2, FAR + TOOTH, 40.0, 26.0, TALL - 16), BRASS if n % 2 else COPPER)


## Half of a small gear, with holes to fly through.
func _gear() -> void:
	for n in GEAR_TEETH / 2:
		var a := TAU * (n + 0.5) / GEAR_TEETH
		_solid(_tooth(a, GEAR - 2, GEAR + TOOTH, 38.0, 24.0, TALL - 22), COPPER if n % 2 else BRASS)
		var b := TAU * n / GEAR_TEETH
		_solid(_arc(GEAR - 34, GEAR, 18 - TALL, TALL - 18, b, b + TAU / GEAR_TEETH), _shade(BRASS))
		_show(_arc(GEAR - 35, GEAR - 34, -6, 6, b, b + TAU / GEAR_TEETH, Vector2.ONE * 0.13), WARM, true)
		_show(_arc(GEAR - 26, GEAR - 12, TALL - 18, TALL - 15, b, b + TAU / GEAR_TEETH), DARK)
	for n in 2: # four spokes in all
		var a := n * PI / 2
		_solid(_beam(_round(a, 30), _round(a, GEAR - 30), 22.0), IVORY)
		_show(_beam(_round(a, 50, 11), _round(a, GEAR - 40, 11), 5.0), COPPER)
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
	var tall := 26.0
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
	tall = 29.0
	_show(outline.call(60.0, length * 0.6, wide * 0.24, wide * 0.16), CORE, true)
	_show(outline.call(length * 0.70, length * 0.9, wide * 0.7, 6.0), CORE, true)
	_lamp(Vector3(length + 6, 0, 0), RED, 40.0, 0.7)
	_side = 1.0
	_finish()
