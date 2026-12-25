class_name MegacityWorks
extends AtlantisWorks
## What stands in the avenues and squares of the megacity, and on its roofs, in the
## streamlined shapes that people of the 1930s gave to the future. One function for each kind,
## listed with weights in Planets. In an avenue each leaves a way through at least 90 m wide
## or high, and leaves the buses the way that Traffic.WAYS gives for it.

const FREE: Array[Vector2] = [Vector2(48, 22), Vector2(100, 118)] ## left open on both sides of an avenue: metres aside, and up
const CREAM := Color("fff0d2")
const TEAL := Color("0f7f8a")
const RUST := Color("e0432a")
const CHROME := Color("e3ebf2")
const BRASS := Color("f7a823")
const COAL := Color("3b2a55")
const PINK := Color("f2557f")
const CYAN := Color("17b3b8")
const AMBER := Color("ffb52e")
const LIME := Color("86c440")
const SCARLET := Color("f03a24")
const VIOLET := Color("7d58c8")
const PEARL := Color("fff3dc")
const ACCENTS: Array[Array] = [[PINK, CYAN, AMBER], [AMBER, SCARLET, PEARL], [CYAN, LIME, PINK], [VIOLET, AMBER, CYAN]] ## of each quarter
const CROWNS := 8
const UPRIGHT := 16 ## first of the tall signs in the picture, see tools/make_signs.py
const POSTERS := 24 ## and of the posters
const FULL := 185.0 ## metres before and behind the middle of an avenue's block that may be built on
const LAWNS: Array[float] = [-75.0, 0.0, 75.0] ## metres aside to the middle of each strip of grass in an avenue
const METALS: Array[Color] = [CHROME, BRASS]

var accents: Array = [] ## the bright colours of this quarter


# Tools --------------------------------------------------------------------------------------------

func _hue(n := -1) -> Color:
	if accents.is_empty():
		accents = ACCENTS[(site.land as Megacity).quarter(site.at.x, site.at.z)]
	return accents[(rng.randi() if n < 0 else n) % 3]


## A strip of grass for each of `n` things in a row, never the same twice running.
func _lawns(n: int) -> Array[float]:
	var out: Array[float] = []
	var at := rng.randi() % 3
	for k in n:
		out.append(LAWNS[at])
		at = (at + 1 + rng.randi() % 2) % 3
	return out


## Does a round thing across an avenue leave the FREE places, low down and along the walls?
static func clear(x: float, y: float, radius: float) -> bool:
	for lane in FREE:
		for side: float in [-1.0, 1.0]:
			if Vector2(x - side * lane.x, y - lane.y).length() < radius + 12.0:
				return false
	return true


## A sign with both faces across the way, in a dark case with a tube of light around it. `turn` turns it about the upright.
func _sign(aside: float, up: float, forward: float, half: Vector2, cell: int, tone: Color, how: Solid.Motion = null, turn := 0.0, hard := true) -> void:
	var basis := _turn(forward) * Basis(Vector3.UP, turn)
	var case := _box(aside, up, forward, Vector3(half.x + 1.5, half.y + 1.5, 2.2), COAL)
	case.basis = basis
	case.hard = hard
	var face := _box(aside, up, forward, Vector3(half.x, half.y, 2.5), tone, 1.0).soft()
	face.basis = basis
	face.rough = 10.0 + cell
	var edge: Array[Solid] = []
	for side: float in [-1.0, 1.0]:
		edge.append(_box(aside, up + side * (half.y + 1.7), forward, Vector3(half.x + 2.2, 0.7, 1.2), tone, 1.0).soft())
		var post := Solid.block(_spot(aside, up, forward) + basis.x * side * (half.x + 1.7), Vector3(0.7, half.y + 1.7, 1.2), basis).painted(tone, 0.0, 1.0).soft()
		parts.append(post)
		edge.append(post)
	for s in edge:
		s.basis = basis
	if how:
		for s: Solid in edge + [case, face]:
			s.moving(how)


## A ball that ends a post in light.
func _lamp(at: Vector3, radius: float, tone: Color, how: Solid.Motion = null) -> void:
	var s := Solid.ball(_spot(at.x, at.y, at.z), radius).painted(tone, 0.0, 1.0)
	s.sides = 10
	parts.append(s)
	if how:
		s.moving(how)


func _dome(at: Vector3, radius: float, color: Color, how: Solid.Motion = null) -> void:
	var s := Solid.ball(_spot(at.x, at.y, at.z), radius).painted(color)
	s.sides = 14
	parts.append(s)
	if how:
		s.moving(how)


func _disc(aside: float, low: float, high: float, forward: float, radius: float, color: Color, end := -1.0, glow := 0.0, how: Solid.Motion = null) -> Solid:
	var s := _pipe(Vector3(aside, low, forward), Vector3(aside, high, forward), radius, color, glow, end)
	s.sides = 16 if radius > 14.0 else 10
	if how:
		s.moving(how)
	return s


## A streamlined pillar with fins and bands of light, from the ground to `top`.
func _pylon(aside: float, forward: float, top: float, radius: float, tone: Color) -> void:
	_disc(aside, -4, top, forward, radius, CREAM, radius * 0.8)
	_disc(aside, -4, 6, forward, radius * 1.5, COAL, radius * 1.2)
	for k in 3:
		_disc(aside, top - 9.0 - k * 7.0, top - 6.5 - k * 7.0, forward, radius * 1.12, tone, -1.0, 1.0).soft()
	_dome(Vector3(aside, top, forward), radius * 0.8, CHROME)


## A rocket as they were drawn before there were any. `size` is its length; it stands on its fins.
func _ship(at: Vector3, size: float, paint: Color, how: Solid.Motion = null, flame := false) -> void:
	var r := size * 0.13
	var made: Array[Solid] = [_pipe(at + Vector3(0, size * 0.16, 0), at + Vector3(0, size * 0.42, 0), r * 0.7, paint, 0.0, r),
		_pipe(at + Vector3(0, size * 0.42, 0), at + Vector3(0, size * 0.66, 0), r, CREAM, 0.0, r * 0.92),
		_pipe(at + Vector3(0, size * 0.66, 0), at + Vector3(0, size * 0.86, 0), r * 0.92, CREAM, 0.0, r * 0.5),
		_pipe(at + Vector3(0, size * 0.86, 0), at + Vector3(0, size, 0), r * 0.5, paint, 0.0, 0.3),
		_pipe(at + Vector3(0, size * 0.50, 0), at + Vector3(0, size * 0.53, 0), r * 1.04, BRASS),
		_pipe(at + Vector3(0, size * 0.10, 0), at + Vector3(0, size * 0.17, 0), r * 0.85, COAL, 0.0, r * 0.5)]
	for s in made:
		s.sides = 14
	for k in 4:
		var way := Vector3(cos(PI * (k * 0.5 + 0.25)), 0, sin(PI * (k * 0.5 + 0.25)))
		var fin := _box(at.x + way.x * r * 1.25, at.y + size * 0.16, at.z + way.z * r * 1.25, Vector3(r * 0.62, size * 0.16, 1.0), paint)
		fin.basis = _turn(at.z) * Basis(Vector3.UP, -atan2(way.z, way.x))
		made.append(fin)
	for k in 3:
		var eye := _pipe(at + Vector3(0, size * (0.60 + k * 0.07), -r * (0.99 - k * 0.12)), at + Vector3(0, size * (0.60 + k * 0.07), r * (0.99 - k * 0.12)), r * 0.24, AMBER, 1.0)
		eye.soft()
		made.append(eye)
	if flame:
		made.append(_pipe(at + Vector3(0, size * 0.10, 0), at + Vector3(0, -size * 0.30, 0), r * 0.55, AMBER, 1.0, 0.4).soft())
		made.append(_pipe(at + Vector3(0, size * 0.10, 0), at + Vector3(0, -size * 0.12, 0), r * 0.42, PEARL, 1.0, 0.3).soft())
	if how:
		for s in made:
			s.moving(how)


## Its pieces hide each other's ends.
func _ring(middle: Vector3, radius: float, thick: float, color := GOLD, n := 12, level := false, how: Solid.Motion = null, glow := 0.0) -> void:
	var from := parts.size()
	super(middle, radius, thick, color, n, level, how, glow)
	for k in range(from, parts.size()):
		parts[k].buried = 3


# In the avenues -----------------------------------------------------------------------------------------

## Two gates with a ring of light in each, and rays that rise from it like a sunrise.
func _sunburst() -> void:
	var tone := _hue()
	for n in 2:
		var f := (n - 0.5) * 170.0
		var up := 156.0
		for side: float in [-1.0, 1.0]:
			_slab(minf(side * wall, side * 114.0), maxf(side * wall, side * 114.0), -4, 236, f, 13, CREAM)
			_slab(minf(side * wall, side * 118.0), maxf(side * wall, side * 118.0), -4, 60, f, 19, RUST)
			_light(side * 113.4, 118, f, Vector3(0.6, 112, 2.0), tone)
		_box(0, 238, f, Vector3(wall, 7, 14), CREAM)
		_box(0, 248, f, Vector3(room * 0.55, 5, 11), RUST)
		_box(0, 256, f, Vector3(room * 0.3, 4, 8), BRASS)
		_ring(Vector3(0, up, f), 74, 5, BRASS, 20)
		_ring(Vector3(0, up, f - 4.0), 70, 1.5, tone, 20, false, null, 1.0)
		_ring(Vector3(0, up, f + 4.0), 70, 1.5, tone, 20, false, null, 1.0)
		for k in 7:
			var turn := PI * (k + 1.0) / 8.0
			var way := Vector3(cos(turn), sin(turn), 0)
			var out := minf(minf(104.0 / maxf(absf(way.x), 0.01), (232.0 - up) / maxf(way.y, 0.01)), 130.0)
			if out > 82.0:
				_pipe(Vector3(0, up, f) + way * 78.0, Vector3(0, up, f) + way * out, 3.0, BRASS if k % 2 else CHROME)


## A clock as wide as the avenue without a face: fly through, but mind its hands.
func _clock() -> void:
	var tone := _hue()
	var hub := Vector3(0, 134, 0)
	for f: float in [-9.0, 9.0]:
		_ring(hub + Vector3(0, 0, f), 78, 4, BRASS, 24)
		_ring(hub + Vector3(0, 0, f * 1.5), 73, 1.3, tone, 24, false, null, 1.0)
	for k in 12:
		var way := Vector3.UP.rotated(Vector3.BACK, TAU * k / 12.0)
		var mark := _box(way.x * 70.0, hub.y + way.y * 70.0, 0, Vector3(1.8 if k % 3 else 3.0, 6.0 if k % 3 else 9.0, 10), CREAM)
		mark.basis = _turn(0.0) * Basis(Vector3.BACK, TAU * k / 12.0)
	var pace := rng.randf_range(0.32, 0.5) * _coin()
	for hand: Array in [[68.0, pace, 4.6, -4.0], [44.0, pace / 5.0, 6.0, 4.0]]:
		var how := _spin(hub, Vector3.BACK, hand[1])
		var s := _pipe(hub + Vector3(0, -12, hand[3]), hub + Vector3(0, hand[0], hand[3]), hand[2], CHROME, 0.0, 1.0).moving(how)
		s.sides = 4
		_box(0, hub.y + hand[0] * 0.5, hand[3], Vector3(1.0, hand[0] * 0.42, hand[2] + 0.4), SCARLET, 1.0).soft().moving(how)
	_pipe(hub - Vector3(0, 0, 13), hub + Vector3(0, 0, 13), 9, BRASS)
	_pipe(hub - Vector3(0, 0, 14.5), hub + Vector3(0, 0, 14.5), 5, tone, 1.0)
	# It hangs from a bridge, with its works above
	_box(0, 230, 0, Vector3(wall, 8, 15), CREAM)
	_box(0, 242, 0, Vector3(room * 0.5, 5, 12), TEAL)
	_box(0, 217, 0, Vector3(7, 7, 11), CHROME)
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(side * 58.0, 186, 0), Vector3(side * 72.0, 226, 0), 3.4, CHROME)
		_pylon(side * 0.1, side * 110.0, 48, 6, tone)
	_disc(0, -4, 50, 0, 9, CREAM, 6)


## Rings of light in a winding row: a line to fly.
func _hoops() -> void:
	var turn := rng.randf() * TAU
	for n in 6:
		var f := (n - 2.5) * 70.0
		var x := 30.0 * sin(turn + n * 1.05)
		var up := 122.0 + 34.0 * sin(turn * 1.7 + n * 0.8)
		var r := 44.0
		while not clear(x, up, r + 4.0) and r > 38.0:
			r -= 1.0
			x *= 0.8
		var tone := _hue(n)
		_ring(Vector3(x, up, f), r + 3.0, 2.6, CHROME, 18)
		_ring(Vector3(x, up, f - 1.6), r, 1.5, tone, 18, false, null, 1.0)
		_ring(Vector3(x, up, f + 1.6), r, 1.5, tone, 18, false, null, 1.0)
		_pipe(Vector3(x, -4, f), Vector3(x, up - r - 2.0, f), 3.4, CHROME, 0.0, 2.2)
		_disc(x, 0, 4, f, 11, COAL, 8)
		for side: float in [-1.0, 1.0]: # fins
			var fin := _box(x + side * (r + 7.0) * 0.707, up + (r + 7.0) * 0.707, f, Vector3(7, 2, 1.6), BRASS)
			fin.basis = _turn(f) * Basis(Vector3.BACK, side * PI * 0.25)


## Posters on three-sided pillars that keep turning.
func _rotary() -> void:
	var side := _coin()
	var first := rng.randi()
	for n in 3:
		var f := (n - 1) * 128.0
		var x := side * 26.0
		side = -side
		var up := 146.0 + 26.0 * (n % 2)
		var how := _spin(Vector3(x, up, f), Vector3.UP, rng.randf_range(0.5, 0.8) * _coin())
		_pipe(Vector3(x, -4, f), Vector3(x, up - 42.0, f), 5, CHROME)
		_disc(x, 0, 5, f, 10, COAL, 7)
		_disc(x, up - 45.0, up - 38.0, f, 16, BRASS, 25, 0.0, how)
		_disc(x, up + 38.0, up + 46.0, f, 26, BRASS, 12, 0.0, how)
		_dome(Vector3(x, up + 47.0, f), 7, CHROME)
		_disc(x, up - 38.0, up + 38.0, f, 14, COAL, -1.0, 0.0, how)
		for k in 3:
			var turn := TAU * k / 3.0
			var out := Vector3(sin(turn), 0, cos(turn)) * 13.0
			var basis := _turn(f) * Basis(Vector3.UP, turn)
			var back := _box(x + out.x, up, f + out.z, Vector3(23.5, 37.5, 1.6), COAL).moving(how)
			back.basis = basis
			var face := _box(x + out.x, up, f + out.z, Vector3(22, 36, 2.0), PEARL, 1.0).soft().moving(how)
			face.basis = basis
			face.rough = 10.0 + POSTERS + (first + n * 3 + k) % 8


## Signs from both walls that reach past the middle. In between is a way for those who weave.
func _blades() -> void:
	var side := _coin()
	for n in 5:
		var f := (n - 2) * 78.0
		var high := (n + int(side > 0.0)) % 2 == 0
		var from := side * wall
		var to := side * -6.0
		var middle := (from + to) * 0.5
		var half := absf(from - to) * 0.5
		var tone := _hue()
		var up := 182.0 if high else 69.0
		var tall := 44.0 if high else 30.0
		_sign(middle, up, f, Vector2(half, tall), rng.randi() % UPRIGHT, tone)
		_disc(to - side * 2.0, up - tall - 3.0, up + tall + 3.0, f, 4.5, CHROME)
		_lamp(Vector3(to - side * 2.0, up + tall + 6.0, f), 4.5, tone)
		for k: float in [-1.0, 1.0]:
			_pipe(Vector3(side * (room - 4.0), up + k * tall * 0.7, f - 12.0), Vector3(middle, up + k * tall * 0.7, f), 1.6, BRASS)
		side = -side


## Bridges of glass from tower to tower, with lifts sliding along inside.
func _skyways() -> void:
	var levels := [50.0, 80.0, 152.0, 186.0, 216.0]
	var last := -1
	for n in 4:
		var pick := rng.randi() % 5
		if pick == last:
			pick = (pick + 2) % 5
		last = pick
		var up: float = levels[pick]
		var f := (n - 1.5) * 96.0
		var slant := rng.randf_range(-24, 24)
		var a := Vector3(-wall, up, f - slant)
		var b := Vector3(wall, up, f + slant)
		var tone := _hue(n)
		var tube := _pipe(a, b, 9, TEAL)
		tube.sides = 12
		for k: float in [-1.0, 1.0]:
			_pipe(a + Vector3(0, k * 9.4, 0), b + Vector3(0, k * 9.4, 0), 1.8, CHROME)
			_pipe(a + Vector3(0, 0, k * 9.2), b + Vector3(0, 0, k * 9.2), 1.7, tone if n % 2 else AMBER, 1.0).soft()
		for k in 7: # ribs
			var at := a.lerp(b, (k + 0.5) / 7.0)
			var way := (b - a).normalized() * 1.5
			_pipe(at - way, at + way, 10.6, BRASS).sides = 12
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 1.0), up, f + side * slant, Vector3(8, 17, 17), CREAM)


## Airships that advertise, rising and sinking at their moorings.
func _airships() -> void:
	var side := _coin()
	for n in 2:
		var f := (n - 0.5) * 190.0
		var x := side * 22.0
		side = -side
		var up := 186.0 if n else 178.0
		var how := _slide(0, 13, 0, rng.randf_range(0.5, 0.8), rng.randf() * TAU)
		var paint: Color = [CHROME, CREAM, RUST][rng.randi() % 3]
		var tone := _hue()
		var line := [[-78.0, 3.0], [-62.0, 14.0], [-34.0, 22.0], [6.0, 25.0], [38.0, 21.0], [62.0, 11.0], [76.0, 2.0]]
		for k in line.size() - 1:
			var s := _pipe(Vector3(x, up, f + line[k][0]), Vector3(x, up, f + line[k + 1][0]), line[k][1], paint if k % 2 else paint.darkened(0.12), 0.0, line[k + 1][1]).moving(how)
			s.sides = 14
		_pipe(Vector3(x, up, f + 5.0), Vector3(x, up, f + 7.0), 25.8, tone, 1.0).soft().moving(how)
		for k in 4:
			var way := Vector3.RIGHT.rotated(Vector3.BACK, PI * 0.5 * k)
			var fin := _box(x + way.x * 17.0, up + way.y * 17.0, f + 62.0, Vector3(11, 1.1, 13), RUST).moving(how)
			fin.basis = _turn(f + 62.0) * Basis(Vector3.BACK, PI * 0.5 * k)
		_box(x, up - 27.0, f - 6.0, Vector3(6, 4.5, 17), COAL).moving(how)
		_box(x, up - 26.5, f - 6.0, Vector3(6.3, 1.4, 15), AMBER, 1.0).soft().moving(how)
		for k: float in [-1.0, 1.0]:
			var face := _box(x + k * 25.0, up + 2.0, f + 4.0, Vector3(33, 11, 0.6), tone, 1.0).soft().moving(how)
			face.basis = _turn(f) * Basis(Vector3.UP, k * PI * 0.5)
			face.rough = 10.0 + rng.randi() % UPRIGHT
			_pipe(Vector3(x + k * 25.0, up, f - 40.0), Vector3(x + k * 25.0, up, f - 30.0), 4, CHROME).moving(how)
		_pylon(x, f, 74, 7, tone) if clear(x, 22, 8) else _pylon(0, f, 74, 7, tone)


## A big wheel along the avenue, turning between the lanes.
func _wheel() -> void:
	var up := 118.0
	var r := 92.0
	var how := _spin(Vector3(0, up, 0), Vector3.RIGHT, rng.randf_range(0.22, 0.34) * _coin())
	var tone := _hue(0)
	var other := _hue(1)
	const N := 20
	for x: float in [-11.0, 11.0]:
		for k in N:
			var a := TAU * k / N
			var b := TAU * (k + 1) / N
			var p := Vector3(x, up + sin(a) * r, cos(a) * r)
			var q := Vector3(x, up + sin(b) * r, cos(b) * r)
			_pipe(p, q, 2.6, CHROME).moving(how)
			_pipe(p + Vector3(signf(x) * 2.2, 0, 0), q + Vector3(signf(x) * 2.2, 0, 0), 1.1, tone if k % 2 else other, 1.0).soft().moving(how)
			if k % 2 == 0:
				_pipe(Vector3(x, up, 0), p, 1.5, BRASS).moving(how)
				_pipe(Vector3(x + signf(x) * 1.4, up + sin(a) * 16.0, cos(a) * 16.0), Vector3(x + signf(x) * 1.4, up + sin(a) * r * 0.82, cos(a) * r * 0.82), 0.9, other, 1.0).soft().moving(how)
	for k in N / 2:
		var a := TAU * k / (N / 2.0)
		_pipe(Vector3(-9, up + sin(a) * r, cos(a) * r), Vector3(9, up + sin(a) * r, cos(a) * r), 7, [RUST, TEAL, CREAM][k % 3]).moving(how)
	_pipe(Vector3(-17, up, 0), Vector3(17, up, 0), 9, BRASS)
	_pipe(Vector3(-18.5, up, 0), Vector3(18.5, up, 0), 5.5, tone, 1.0)
	for x: float in [-15.0, 15.0]:
		for end: float in [-1.0, 1.0]:
			_pipe(Vector3(x, -4, end * 52.0), Vector3(x, up, 0), 4, CREAM)
	_box(0, 5, 0, Vector3(20, 8, 66), COAL)
	_box(0, 13.6, 0, Vector3(20.4, 0.8, 66.4), tone, 1.0).soft()


## Cranes that swing girders and crates across the avenue.
func _cranes() -> void:
	var side := _coin()
	for n in 3:
		var f := (n - 1) * 128.0
		var x := side * (room - 5.0)
		var top := 212.0 + 8.0 * n
		_box(x, top * 0.5, f, Vector3(6, top * 0.5 + 4.0, 6), BRASS)
		for k in 9:
			_box(x, 12.0 + k * 24.0, f, Vector3(7, 1.6, 7), COAL)
		var how := _swing(Vector3(x, top, f), Vector3.UP, 0.72, rng.randf_range(0.42, 0.62), rng.randf() * TAU)
		var far := x - side * (room - 5.0 + rng.randf_range(6, 26))
		_box((x + far) * 0.5, top + 7.0, f, Vector3(absf(x - far) * 0.5, 2.4, 4), BRASS).moving(how)
		_pipe(Vector3(x, top + 28.0, f), Vector3(far, top + 9.0, f), 1.0, CHROME).moving(how)
		_box(x, top + 14.0, f, Vector3(5, 15, 5), RUST).moving(how)
		_box(x - side * 9.0, top + 2.0, f, Vector3(5, 5, 6), CREAM).moving(how)
		_box(x - side * 14.2, top + 3.0, f, Vector3(0.5, 2.6, 5), AMBER, 1.0).soft().moving(how)
		var hang: float = [68.0, 166.0, 70.0][n]
		var hook := far + side * 12.0
		_pipe(Vector3(hook, hang + 9.0, f), Vector3(hook, top + 6.0, f), 0.8, CHROME).soft().moving(how)
		if n == 1:
			for k: float in [-6.0, 0.0, 6.0]:
				_box(hook, hang, f + k, Vector3(1.6, 5.0, 28) if k == 0.0 else Vector3(4, 1.6, 28), RUST).moving(how)
		else:
			_box(hook, hang, f, Vector3(12, 9, 12), [TEAL, RUST][n / 2]).moving(how)
			_box(hook, hang, f, Vector3(12.4, 1.2, 12.4), AMBER, 1.0).soft().moving(how)
		_lamp(Vector3(far, top + 11.0, f), 2.6, SCARLET, how)
		side = -side


## A giant of a robot that directs the traffic.
func _robot() -> void:
	var tone := _hue()
	var steel := CHROME
	_disc(0, -4, 7, 0, 32, COAL, 27)
	_disc(0, 7, 9, 0, 28, tone, -1.0, 1.0).soft()
	for side: float in [-1.0, 1.0]:
		_disc(side * 13.0, 6, 34, 0, 10, steel, 7)
		_dome(Vector3(side * 13.0, 40, 0), 9, BRASS)
		_disc(side * 13.0, 44, 78, 0, 7, steel, 11)
	_disc(0, 74, 92, 0, 22, TEAL, 17)
	_disc(0, 92, 150, 0, 17, steel, 34)
	_disc(0, 150, 158, 0, 34, steel, 20)
	for face: float in [-1.0, 1.0]: # his heart is a clock
		_pipe(Vector3(0, 128, face * 24.0), Vector3(0, 128, face * 31.0), 11, BRASS)
		_pipe(Vector3(0, 128, face * 31.0), Vector3(0, 128, face * 32.0), 8.5, tone, 1.0).soft()
	_disc(0, 158, 164, 0, 9, COAL)
	var look := _swing(Vector3(0, 164, 0), Vector3.UP, 0.7, 0.6, rng.randf() * TAU)
	_disc(0, 164, 188, 0, 15, steel, 17, 0.0, look)
	_dome(Vector3(0, 188, 0), 17, steel, look)
	for face: float in [-1.0, 1.0]:
		_box(0, 180, face * 14.0, Vector3(11, 2.6, 4), SCARLET if face < 0.0 else LIME, 1.0).soft().moving(look)
		_box(0, 170, face * 13.6, Vector3(7, 1.5, 3), COAL).moving(look)
		_pipe(Vector3(face * 15.0, 180, 0), Vector3(face * 21.0, 180, 0), 5, BRASS).moving(look)
	_pipe(Vector3(0, 203, 0), Vector3(0, 218, 0), 1.2, BRASS).moving(look)
	_lamp(Vector3(0, 219, 0), 3.2, tone, look)
	# Both arms go round with his shoulders, above the upper lanes
	var how := _swing(Vector3(0, 146, 0), Vector3.UP, 1.25, rng.randf_range(0.5, 0.72), rng.randf() * TAU)
	for side: float in [-1.0, 1.0]:
		_dome(Vector3(side * 38.0, 146, 0), 12, BRASS, how)
		_pipe(Vector3(side * 44.0, 146, 0), Vector3(side * 72.0, 148, 0), 7, steel, 0.0, 6).moving(how)
		_dome(Vector3(side * 74.0, 148, 0), 7.5, BRASS, how)
		_pipe(Vector3(side * 78.0, 149, 0), Vector3(side * 100.0, 151, 0), 6, steel, 0.0, 7).moving(how)
		_box(side * 108.0, 152, 0, Vector3(8, 9, 3.5), CREAM).moving(how)
		_pipe(Vector3(side * 108.0, 152, -4.5), Vector3(side * 108.0, 152, 4.5), 6.5, SCARLET if side < 0.0 else LIME, 1.0).soft().moving(how)


## Rockets that hop up from their pads and land on their tails again, on any of the strips of grass.
func _rockets() -> void:
	var pace := rng.randf_range(0.55, 0.8)
	var phase := rng.randf() * TAU
	var lawns := _lawns(3)
	for n in 3:
		var f := n * 120.0 - 130.0 # between the palms
		var x := lawns[n]
		var how := _slide(0, 58, 0, pace, phase + n * 2.1)
		_ship(Vector3(x, 70, f), 88, [RUST, TEAL, SCARLET.darkened(0.2)][n], how, true)
		_disc(x, -4, 5, f, 26, COAL, 21)
		_ring(Vector3(x, 5.6, f), 20, 1.3, _hue(n), 14, true, null, 1.0)
		for k in 3: # and mist on the ground
			parts.append(Solid.ball(_spot(x + (k - 1) * 13.0, 5, f + (k % 2) * 8.0), 7.0).painted(CREAM).soft())


## Atoms as big as houses, with rings that tumble around a glowing heart.
func _atoms() -> void:
	var side := _coin()
	for n in 2:
		var f := (n - 0.5) * 190.0
		var x := side * 24.0
		side = -side
		var hub := Vector3(x, 128, f)
		var r := 56.0
		_lamp(hub, 14, _hue(n))
		for k in 3:
			var tilt := Vector3.RIGHT.rotated(Vector3.UP, PI * k / 3.0)
			var how := _spin(hub, tilt, rng.randf_range(0.5, 0.9) * _coin())
			_ring(hub, r - k * 8.0, 2.4, METALS[k % 2], 18, true, how)
			_lamp(hub + tilt.cross(Vector3.UP).normalized() * (r - k * 8.0), 6, _hue(k), how)
		_pipe(Vector3(x, 142, f), Vector3(x, 240, f), 3, CHROME)
		_box(0, 241, f, Vector3(wall, 5, 9), CREAM)
		_light(0, 235.4, f, Vector3(room * 0.9, 0.7, 2), _hue(n))


## Lifts that run up and down on open rails.
func _lifts() -> void:
	var phase := rng.randf() * TAU
	var first := rng.randi() % 2
	for n in 5:
		var f := (n - 2) * 82.0
		var tone := _hue(n)
		for x: float in ([0.0] if (n + first) % 2 else [-74.0, 74.0]):
			for k: float in [-1.0, 1.0]:
				_box(x, 118, f + k * 9.0, Vector3(1.6, 122, 1.6), CHROME)
			_disc(x, -4, 5, f, 14, COAL, 11)
			_disc(x, 236, 242, f, 13, BRASS, 8)
			var how := _slide(0, 84, 0, rng.randf_range(0.7, 1.1), phase + n * 1.3 + x)
			_disc(x, 106, 132, f, 9, AMBER if n % 2 else CYAN, -1.0, 0.75, how)
			for k in 4:
				_disc(x, 105.0 + k * 9.0, 107.5 + k * 9.0, f, 10, CREAM, -1.0, 0.0, how)
			_disc(x, 134, 144, f, 10, RUST, 3, 0.0, how)
			_disc(x, 96, 105, f, 3, RUST, 10, 0.0, how)
		_box(0, 246, f, Vector3(wall, 4, 7), CREAM)
		_light(0, 241.4, f, Vector3(room, 0.7, 1.4), tone)


## Restaurants shaped like flying saucers, on stalks.
func _saucers() -> void:
	var side := _coin()
	for n in 4:
		var f := (n - 1.5) * 104.0
		var x := side * 73.0
		side = -side
		var up := rng.randf_range(158, 196)
		var tone := _hue(n)
		var how := _spin(Vector3(x, up, f), Vector3.UP, 0.4)
		_disc(x, -4, up - 8.0, f, 7, CREAM, 4)
		_disc(x, 0, 6, f, 11, COAL, 8)
		_disc(x, up - 12.0, up - 1.0, f, 14, CHROME, 40)
		_disc(x, up - 1.0, up + 3.0, f, 40, AMBER, -1.0, 0.8, how)
		_disc(x, up + 3.0, up + 11.0, f, 41, CHROME, 17)
		_dome(Vector3(x, up + 10.0, f), 15, TEAL)
		_pipe(Vector3(x, up + 24.0, f), Vector3(x, up + 40.0, f), 1.2, BRASS)
		_lamp(Vector3(x, up + 41.0, f), 3, SCARLET)
		for k in 8:
			var a := TAU * k / 8.0
			_lamp(Vector3(x + cos(a) * 41.0, up + 1.0, f + sin(a) * 41.0), 2.6, tone, how)
		_box(side * -(room - 24.0), up + 4.0, f, Vector3(26, 2, 5), CREAM)


## A shopping arcade right over the avenue, with lamps that hang low.
func _galleria() -> void:
	var up := 158.0
	var tone := _hue(0)
	for n in 7:
		var f := (n - 3) * 58.0
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 1.0), up * 0.5, f, Vector3(8, up * 0.5 + 4.0, 7), CREAM)
			_light(side * (room - 9.6), up * 0.5, f, Vector3(0.6, up * 0.46, 1.6), tone)
			_disc(side * 74.0, -4, up, f, 5, BRASS, 4)
			_disc(side * 74.0, up - 14.0, up, f, 4.5, CHROME, 12)
			var rib := _box(side * room * 0.5, up + 18.0, f, Vector3(room * 0.53, 3.4, 4), CHROME)
			rib.basis = _turn(f) * Basis(Vector3.BACK, -side * 0.27)
		_box(0, up + 3.0, f, Vector3(wall, 3, 4), CREAM)
		if n % 2 == 0:
			var low := rng.randf_range(96, 126)
			_pipe(Vector3(0, low, f), Vector3(0, up, f), 1.2, BRASS)
			for k in 3:
				_ring(Vector3(0, low + k * 9.0, f), 18.0 - k * 5.0, 2.2, _hue(k), 12, true, null, 1.0)
			_dome(Vector3(0, low - 3.0, f), 6, PEARL)
	for n in 6: # the panes
		for side: float in [-1.0, 1.0]:
			var pane := _box(side * room * 0.5, up + 18.0, (n - 2.5) * 58.0, Vector3(room * 0.53, 0.8, 25), CYAN)
			pane.basis = _turn((n - 2.5) * 58.0) * Basis(Vector3.BACK, -side * 0.27)
			pane.rough = 2.0
	for f: float in [-182.0, 182.0]:
		_sign(0, up + 46.0, f, Vector2(62, 30), rng.randi() % UPRIGHT, _hue(1))


## Wrecking balls. The owner has not paid.
func _wreckers() -> void:
	var phase := rng.randf() * TAU
	var pace := rng.randf_range(0.95, 1.25)
	for n in 3:
		var f := (n - 1) * 132.0
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 4.0), 114, f, Vector3(7, 118, 9), [RUST, TEAL, BRASS][n])
			_lamp(Vector3(side * (room - 4.0), 244, f), 4, SCARLET)
		_box(0, 232, f, Vector3(wall, 7, 8), [RUST, TEAL, BRASS][n])
		for k in 8:
			_box((k - 3.5) * room / 4.0, 232, f, Vector3(3, 7.4, 8.4), COAL if k % 2 else AMBER)
		var how := _swing(Vector3(0, 226, f), Vector3.BACK, 0.5, pace, phase + n * 1.7)
		_pipe(Vector3(0, 226, f), Vector3(0, 116, f), 1.8, CHROME).moving(how)
		_dome(Vector3(0, 100, f), 17, SCARLET, how)
		_ring(Vector3(0, 100, f), 17.4, 1.6, AMBER, 14, true, how, 1.0)
		_disc(0, 114, 122, f, 7, BRASS, 3, 0.0, how)


## Cinema screens in the middle of the road, one high and one low.
func _screens() -> void:
	var first := rng.randi()
	for n in 3:
		var f := (n - 1) * 158.0
		var high := n % 2 == first % 2
		var tone := _hue(n)
		if high:
			_sign(0, 186, f, Vector2(70, 43), rng.randi() % UPRIGHT, tone)
			for side: float in [-1.0, 1.0]:
				_pipe(Vector3(side * (room - 7.0), -4, f), Vector3(side * (room - 7.0), 238, f), 4, CHROME)
				_lamp(Vector3(side * (room - 7.0), 242, f), 5, tone)
				_pipe(Vector3(side * 73.0, 141, f), Vector3(side * 73.0, 234, f), 2.6, CHROME)
			_box(0, 234, f, Vector3(room - 7.0, 2.6, 3), CHROME)
			for k in 5:
				_box((k - 2) * 30.0, 234.0 + 5.0 * (2 - absi(k - 2)), f, Vector3(13, 4.0 + 5.0 * (2 - absi(k - 2)), 4), [CREAM, BRASS][k % 2])
		else:
			_sign(0, 70, f, Vector2(24, 40), POSTERS + rng.randi() % 8, PEARL)
			_disc(0, -4, 30, f, 16, COAL, 13)
			for side: float in [-1.0, 1.0]:
				_disc(side * 28.0, 34, 116, f, 3.4, tone, -1.0, 1.0)
				_dome(Vector3(side * 28.0, 118, f), 5, CHROME)
			for k in 3:
				_box(0, 114.0 + k * 7.0, f, Vector3(27.0 - k * 8.0, 3.4, 6.0 - k), [CREAM, RUST, BRASS][k])


## Two revolving doors as big as houses, each on a strip of grass of its own. Beside them the avenue
## is open from the ground up, so there is a way around and over them as well as under.
func _revolver() -> void:
	const LONG := 48.0 ## metres from the pole to the end of a leaf
	const UP := 66.0
	var tone := _hue(0)
	var lawns := _lawns(2)
	for n in 2:
		var f := n * 200.0 - 90.0 # between the palms
		var x := lawns[n]
		var how := _spin(Vector3(x, UP, f), Vector3.UP, rng.randf_range(0.45, 0.65) * (1.0 if n else -1.0))
		for k in 3:
			var way := Vector3(cos(PI * k / 3.0), 0, sin(PI * k / 3.0))
			var leaf := _box(x, UP, f, Vector3(LONG, 25, 1.6), RUST).moving(how)
			leaf.basis = _turn(f) * Basis(Vector3.UP, -PI * k / 3.0)
			for side: float in [-1.0, 1.0]:
				var poster := _box(x + way.x * 30.0 * side, UP, f + way.z * 30.0 * side, Vector3(12, 23.5, 1.9), CREAM, 1.0).moving(how)
				poster.basis = leaf.basis
				poster.rough = 10.0 + POSTERS + rng.randi() % 8
				poster.hard = false
				var end := way * side * (LONG + 1.0)
				_pipe(Vector3(x, UP - 26.0, f) + end, Vector3(x, UP + 26.0, f) + end, 2.4, [tone, _hue(1), _hue(2)][k], 1.0).moving(how)
			for up: float in [UP - 25.0, UP + 25.0]:
				_pipe(Vector3(x, up, f) - way * (LONG + 1.0), Vector3(x, up, f) + way * (LONG + 1.0), 2.4, BRASS).moving(how)
		_disc(x, -4, UP + 34.0, f, 7, CREAM, 5)
		_lamp(Vector3(x, UP + 37.0, f), 6, tone)


## The express line: trains shoot from tower to tower. Their lamps warn before they come.
func _expresses() -> void:
	var levels := [58.0, 88.0, 152.0, 188.0, 216.0]
	var from := rng.randi() % 5
	for n in 4:
		var f := (n - 1.5) * 100.0
		var up: float = levels[(from + n * 2) % 5]
		var tone := _hue(n)
		_box(0, up - 7.0, f, Vector3(wall, 2.2, 3), CHROME)
		_light(0, up - 9.6, f, Vector3(room, 0.6, 1.2), tone)
		var how := Solid.Motion.new()
		how.course = _turn(f) * Vector3(_coin() * (wall + 130.0), 0, 0)
		how.pace = rng.randf_range(0.85, 1.15)
		how.phase = rng.randf() * TAU
		for k in 3:
			var x := (k - 1) * 40.0
			_box(x, up, f, Vector3(18.5, 5.4, 5), [CREAM, RUST, CREAM][k]).moving(how)
			_box(x, up + 1.4, f, Vector3(17, 1.5, 5.3), AMBER, 1.0).soft().moving(how)
			_box(x, up - 2.6, f, Vector3(18.7, 0.6, 5.2), BRASS).moving(how)
		for end: float in [-1.0, 1.0]:
			_pipe(Vector3(end * 58.0, up, f), Vector3(end * 72.0, up - 1.5, f), 5.6, RUST, 0.0, 1.8).moving(how)
			_lamp(Vector3(end * 71.0, up - 1.0, f), 2.4, PEARL, how)
			_ring_wall(end * room, up, f, 13, tone)


## The mouth of a tunnel in the wall beside the avenue.
func _ring_wall(aside: float, up: float, forward: float, radius: float, tone: Color) -> void:
	for k in 12:
		var a := TAU * k / 12.0
		var b := TAU * (k + 1) / 12.0
		_pipe(Vector3(aside, up + sin(a) * radius, forward + cos(a) * radius), Vector3(aside, up + sin(b) * radius, forward + cos(b) * radius), 2.6, BRASS)
		_pipe(Vector3(aside * 0.975, up + sin(a) * (radius - 2.0), forward + cos(a) * (radius - 2.0)), Vector3(aside * 0.975, up + sin(b) * (radius - 2.0), forward + cos(b) * (radius - 2.0)), 0.9, tone, 1.0).soft()


# On squares -------------------------------------------------------------------------------------------------

## A tower like a needle, with a restaurant that turns.
func _needle() -> void:
	var tone := _hue()
	for k in 3:
		var a := TAU * k / 3.0
		_pipe(Vector3(cos(a) * 46.0, -4, sin(a) * 46.0), Vector3(cos(a) * 9.0, 190, sin(a) * 9.0), 7, CREAM, 0.0, 5)
		_pipe(Vector3(cos(a) * 9.0, 190, sin(a) * 9.0), Vector3(cos(a) * 24.0, 292, sin(a) * 24.0), 5, CREAM, 0.0, 4)
	_disc(0, -4, 290, 0, 6, CHROME)
	for up: float in [60.0, 120.0, 180.0]:
		_disc(0, up, up + 3.0, 0, 40.0 - up * 0.16, tone, -1.0, 1.0)
	var how := _spin(Vector3(0, 300, 0), Vector3.UP, 0.3)
	_disc(0, 284, 298, 0, 26, CHROME, 64)
	_disc(0, 298, 304, 0, 64, AMBER, -1.0, 0.8, how)
	_disc(0, 304, 318, 0, 66, CHROME, 30)
	_disc(0, 318, 330, 0, 24, TEAL, 12)
	_disc(0, 330, 420, 0, 5, BRASS, 0.4)
	_lamp(Vector3(0, 421, 0), 4, SCARLET)
	for k in 12:
		var a := TAU * k / 12.0
		_lamp(Vector3(cos(a) * 65.0, 301, sin(a) * 65.0), 3, tone, how)


## A rocket about to leave, and the tower that holds it.
func _rocketport() -> void:
	_disc(0, -4, 10, 0, 74, COAL, 62)
	_ring(Vector3(0, 11, 0), 58, 1.6, _hue(0), 22, true, null, 1.0)
	_ship(Vector3(0, 12, 0), 250, [RUST, TEAL, CHROME][rng.randi() % 3])
	var x := 62.0
	_box(x, 120, 0, Vector3(9, 124, 9), BRASS)
	for k in 9:
		_box(x, 14.0 + k * 26.0, 0, Vector3(11, 2, 11), COAL)
		_light(x - 11.4, 14.0 + k * 26.0, 0, Vector3(0.6, 0.8, 9), AMBER)
	for up: float in [96.0, 158.0, 206.0]:
		_box(x * 0.62, up, 0, Vector3(18, 3, 4), CREAM)
	_lamp(Vector3(x, 250, 0), 5, SCARLET)
	for k in 6:
		var a := TAU * (k + 0.5) / 6.0
		_pylon(cos(a) * 124.0, sin(a) * 124.0, 34, 4, _hue(1))


## The earth in bronze, with rockets that go around it.
func _globe() -> void:
	var up := 150.0
	var r := 78.0
	var how := _spin(Vector3(0, up, 0), Vector3(0.25, 1, 0).normalized(), 0.22)
	for k in 6:
		var tilt := PI * k / 6.0
		var way := Vector3(cos(tilt), 0, sin(tilt))
		for n in 18:
			var a := TAU * n / 18.0
			var b := TAU * (n + 1) / 18.0
			_pipe(Vector3(0, up, 0) + (way * cos(a) + Vector3.UP * sin(a)) * r, Vector3(0, up, 0) + (way * cos(b) + Vector3.UP * sin(b)) * r, 2.2, BRASS).moving(how)
	for k: float in [-0.6, 0.0, 0.6]:
		_ring(Vector3(0, up + sin(k) * r, 0), cos(k) * r, 2.0, BRASS, 18, true, how)
	var core := Solid.ball(_spot(0, up, 0), r * 0.62).painted(CYAN.darkened(0.45), 0.0, 0.7)
	core.sides = 14
	parts.append(core)
	for k in 3:
		var tilt := Basis(Vector3.BACK, [0.35, -0.5, 0.1][k]) * Vector3.UP
		var orbit := _spin(Vector3(0, up, 0), tilt, [0.8, -0.6, 0.45][k])
		var far := 104.0 + k * 13.0
		var out := tilt.cross(Vector3.FORWARD).normalized()
		var along := tilt.cross(out)
		for n in 24:
			var a := TAU * n / 24.0
			var b := TAU * (n + 1) / 24.0
			_pipe(Vector3(0, up, 0) + (out * cos(a) + along * sin(a)) * far, Vector3(0, up, 0) + (out * cos(b) + along * sin(b)) * far, 1.0, _hue(k), 1.0).soft()
		_pipe(Vector3(0, up, 0) + out * far - along * 16.0, Vector3(0, up, 0) + out * far + along * 10.0, 6, [RUST, CHROME, TEAL][k], 0.0, 1).moving(orbit)
	for k in 3:
		var a := TAU * k / 3.0
		_pipe(Vector3(cos(a) * 60.0, -4, sin(a) * 60.0), Vector3(cos(a) * 14.0, up - r + 2.0, sin(a) * 14.0), 6, CREAM, 0.0, 4)
	_disc(0, -4, 6, 0, 84, COAL, 76)
	_ring(Vector3(0, 6.6, 0), 74, 1.4, CYAN, 22, true, null, 1.0)


## A garden under glass.
func _biodome() -> void:
	var r := 104.0
	_disc(0, -4, 12, 0, r + 16.0, CREAM, r + 8.0)
	_disc(0, 12, 14, 0, r + 6.0, _hue(0), -1.0, 1.0)
	var glass := Solid.ball(_spot(0, 14, 0), r).painted(LEAF.darkened(0.15), 0.0, 0.45)
	glass.sides = 16
	parts.append(glass)
	for k in 8:
		var way := Vector3(cos(PI * k / 8.0), 0, sin(PI * k / 8.0))
		for n in 9:
			var a := PI * n / 9.0
			var b := PI * (n + 1) / 9.0
			_pipe(Vector3(0, 14, 0) + (way * cos(a) + Vector3.UP * sin(a)) * (r + 1.0), Vector3(0, 14, 0) + (way * cos(b) + Vector3.UP * sin(b)) * (r + 1.0), 2.2, CHROME)
	for up: float in [40.0, 74.0]:
		_ring(Vector3(0, 14.0 + up, 0), sqrt(r * r - up * up) + 1.0, 1.8, BRASS, 20, true)
	_disc(0, 114, 140, 0, 12, CREAM, 5)
	_lamp(Vector3(0, 146, 0), 7, _hue(1))


## Landing pads for flying cars, one above the other.
func _carport() -> void:
	_disc(0, -4, 250, 0, 15, CREAM, 11)
	for n in 5:
		var up := 44.0 + n * 46.0
		var a := n * 2.2 + rng.randf()
		var at := Vector3(cos(a) * 44.0, up, sin(a) * 44.0)
		_disc(at.x, up - 8.0, up, at.z, 22, CHROME, 38)
		_disc(at.x, up, up + 1.6, at.z, 38, COAL)
		_ring(Vector3(at.x, up + 2.0, at.z), 34, 1.2, _hue(n), 18, true, null, 1.0)
		for k in 3:
			var b := TAU * k / 3.0 + a
			_pipe(at + Vector3(cos(b) * 18.0 - 6.0, 6, sin(b) * 18.0), at + Vector3(cos(b) * 18.0 + 6.0, 6, sin(b) * 18.0), 3.2, Traffic.PAINT[(n * 3 + k) % 8], 0.0, 2.4)
	_disc(0, 250, 262, 0, 26, RUST, 12)
	_disc(0, 262, 318, 0, 3, BRASS, 0.4)
	_lamp(Vector3(0, 319, 0), 4, SCARLET)


## Rockets on long arms, for children of all sizes.
func _carousel() -> void:
	var up := 150.0
	var how := _spin(Vector3(0, up, 0), Vector3.UP, 0.7 * _coin())
	_disc(0, -4, 8, 0, 60, COAL, 50)
	_disc(0, 0, up + 20.0, 0, 13, CREAM, 8)
	_disc(0, up - 12.0, up + 8.0, 0, 24, RUST, -1.0, 0.0, how)
	_disc(0, up + 20.0, up + 44.0, 0, 26, BRASS, 2)
	_lamp(Vector3(0, up + 48.0, 0), 5, _hue(0))
	for k in 6:
		var a := TAU * k / 6.0
		var way := Vector3(cos(a), 0, sin(a))
		var along := Vector3(-sin(a), 0, cos(a)) * signf(how.spin) * -1.0
		var end := way * 116.0 + Vector3(0, up + 22.0 * (k % 2) - 26.0, 0)
		_pipe(way * 20.0 + Vector3(0, up, 0), end, 3, CHROME).moving(how)
		_pipe(way * 20.0 + Vector3(0, up + 3.4, 0), end + Vector3(0, 3.4, 0), 0.9, _hue(k), 1.0).soft().moving(how)
		_pipe(end - along * 20.0, end + along * 4.0, 5, [RUST, TEAL, CREAM][k % 3], 0.0, 7).moving(how)
		_pipe(end + along * 4.0, end + along * 24.0, 7, [RUST, TEAL, CREAM][k % 3], 0.0, 0.6).moving(how)
		_pipe(end - along * 20.0, end - along * 34.0, 3.4, AMBER, 1.0, 0.4).soft().moving(how)


## A cocktail of light, twenty floors tall.
func _cocktail() -> void:
	var tone := _hue(0)
	var other := _hue(1)
	_disc(0, -4, 60, 0, 58, CREAM, 50)
	_disc(0, 60, 74, 0, 40, RUST, 34)
	_ring(Vector3(0, 61, 0), 48, 1.6, tone, 20, true, null, 1.0)
	_disc(0, 74, 160, 0, 4, tone, -1.0, 1.0)
	_ring(Vector3(0, 78, 0), 26, 2.4, tone, 16, true, null, 1.0)
	for k in 14:
		var a := TAU * k / 14.0
		_pipe(Vector3(cos(a) * 4.0, 160, sin(a) * 4.0), Vector3(cos(a) * 62.0, 238, sin(a) * 62.0), 2.0, tone, 1.0)
	_ring(Vector3(0, 238, 0), 62, 3, tone, 20, true, null, 1.0)
	_disc(0, 166, 222, 0, 5, other, 48, 0.8)
	_pipe(Vector3(-22, 190, 0), Vector3(52, 272, 10), 1.6, PEARL, 1.0)
	_lamp(Vector3(16, 232, 4), 11, LIME)
	_lamp(Vector3(16, 232, -7), 3, SCARLET)
	for k in 3:
		_ring(Vector3(0, 84.0 + k * 16.0, 0), 11, 1.4, other, 10, true, _slide(0, 8, 0, 1.4, k * 0.8), 1.0)


## A stadium, with a match on.
func _stadium() -> void:
	const N := 28
	var wide := 116.0
	var deep := 88.0
	_disc(0, -4, 3, 0, 60, Color("5fa046"))
	for k in N:
		var a := TAU * k / N
		var b := TAU * (k + 1) / N
		for tier: Array in [[0.70, 8.0, 9.0, MegacityWorks.SCARLET], [0.84, 20.0, 9.0, MegacityWorks.CREAM], [0.98, 33.0, 9.0, MegacityWorks.SCARLET], [1.06, 44.0, 6.0, MegacityWorks.CREAM]]:
			_pipe(Vector3(cos(a) * wide * tier[0], tier[1], sin(a) * deep * tier[0]), Vector3(cos(b) * wide * tier[0], tier[1], sin(b) * deep * tier[0]), tier[2], tier[3]).with_buried(3).sides = 6
		if k % 2 == 0:
			_pipe(Vector3(cos(a) * wide * 1.12, -4, sin(a) * deep * 1.12), Vector3(cos(a) * wide * 1.08, 46, sin(a) * deep * 1.08), 3, CREAM).with_buried(3)
	for k in 4: # lamps for the evening
		var a := TAU * (k + 0.5) / 4.0
		var at := Vector3(cos(a) * wide * 1.16, 0, sin(a) * deep * 1.16)
		_pipe(at + Vector3(0, -4, 0), at + Vector3(0, 92, 0), 2.4, CHROME, 0.0, 1.6)
		var board := _box(at.x, 98, at.z, Vector3(13, 7, 1.6), PEARL, 1.0)
		board.basis = _turn(at.z) * Basis(Vector3.UP, PI * 0.5 - a)


# On roofs -----------------------------------------------------------------------------------------------------

## What a building ends in. Up is counted from its roof, which is square and `half` metres to each side.
func crown(kind: int, half: float) -> void:
	var tone: Color = accents[rng.randi() % 3]
	var paint: Color = [CREAM, CHROME, TEAL, BRASS][rng.randi() % 4]
	var r := minf(half, 34.0)
	match kind:
		0: # a needle on steps
			_disc(0, -2, 12, 0, r * 0.9, paint, r * 0.75)
			_disc(0, 12, 26, 0, r * 0.6, CHROME, r * 0.42)
			_disc(0, 26, 96, 0, r * 0.26, BRASS, 0.6)
			_disc(0, 27, 29, 0, r * 0.5, tone, -1.0, 1.0)
			_lamp(Vector3(0, 98, 0), 3, SCARLET)
		1: # a dome
			_disc(0, -2, 9, 0, r, paint)
			_disc(0, 9, 11, 0, r * 0.98, tone, -1.0, 1.0)
			_dome(Vector3(0, 10, 0), r * 0.9, CHROME if paint != CHROME else TEAL)
			_disc(0, 8.0 + r * 0.85, 40.0 + r * 0.85, 0, 2, BRASS, 0.3)
		2: # rings of light around a mast
			_disc(0, -2, 10, 0, r * 0.7, paint, r * 0.5)
			_disc(0, 10, 92, 0, 3, CHROME, 1)
			for k in 3:
				_ring(Vector3(0, 30.0 + k * 20.0, 0), r * (0.95 - k * 0.25), 1.8, tone, 16, true, null, 1.0)
				for n in 3:
					var way := Vector3(cos(TAU * n / 3.0), 0, sin(TAU * n / 3.0))
					_pipe(Vector3(0, 30.0 + k * 20.0, 0), Vector3(0, 30.0 + k * 20.0, 0) + way * r * (0.95 - k * 0.25), 0.9, CHROME)
			_lamp(Vector3(0, 93, 0), 3, SCARLET)
		3: # fins that lean together
			for k in 4:
				var way := Vector3(cos(PI * 0.5 * k), 0, sin(PI * 0.5 * k))
				var fin := _box(way.x * r * 0.45, 24, way.z * r * 0.45, Vector3(r * 0.42, 26, 2), paint)
				fin.basis = _turn(0.0) * Basis(Vector3.UP, -PI * 0.5 * k)
				var edge := _box(way.x * (r * 0.87 + 0.8), 24, way.z * (r * 0.87 + 0.8), Vector3(0.7, 26, 1.2), tone, 1.0).soft()
				edge.basis = fin.basis
			_disc(0, 0, 66, 0, 5, tone, 3, 1.0)
			_disc(0, 66, 82, 0, 5, BRASS, 0.4)
		4: # the owner's name, on both sides
			var wide := clampf(half * 1.1, 26.0, 46.0)
			for side: float in [-1.0, 1.0]:
				_pipe(Vector3(side * wide * 0.7, -2, 0), Vector3(side * wide * 0.7, 18, 0), 1.8, CHROME)
			_sign(0, 18.0 + wide * 0.5, 0, Vector2(wide, wide * 0.5), rng.randi() % UPRIGHT, tone, null, rng.randi_range(0, 1) * PI * 0.5)
		5: # a mast for airships
			_disc(0, -2, 16, 0, r * 0.8, paint, r * 0.4)
			_disc(0, 16, 60, 0, r * 0.3, paint, r * 0.2)
			_disc(0, 60, 66, 0, r * 0.2, CHROME, r * 0.62)
			_disc(0, 66, 68, 0, r * 0.62, AMBER, -1.0, 0.8)
			_disc(0, 68, 76, 0, r * 0.62, CHROME, r * 0.2)
			_disc(0, 76, 112, 0, 1.6, BRASS, 0.4)
		6: # water, and a garden
			for side: float in [-1.0, 1.0]:
				_disc(side * r * 0.45, 0, 18, r * 0.3 * side, r * 0.34, RUST)
				_disc(side * r * 0.45, 18, 25, r * 0.3 * side, r * 0.38, CHROME, 1)
		_: # a lantern
			_disc(0, -2, 6, 0, r * 0.85, paint)
			_disc(0, 6, 34, 0, r * 0.55, AMBER if rng.randf() < 0.5 else tone, -1.0, 0.7)
			for k in 8:
				var a := TAU * k / 8.0
				_pipe(Vector3(cos(a) * r * 0.62, 4, sin(a) * r * 0.62), Vector3(cos(a) * r * 0.62, 36, sin(a) * r * 0.62), 1.8, paint)
			_disc(0, 36, 41, 0, r * 0.75, paint)
			_disc(0, 41, 62, 0, r * 0.5, CHROME, 2)


## A tower that is round, in drums that get smaller, with rounded ledges.
func round_tower(radius: float, busy: float) -> void:
	var r := radius
	var up := -2.0
	var tone: Color = accents[rng.randi() % 3]
	var paint: Color = [CREAM, CREAM.darkened(0.25), TEAL.lerp(CREAM, 0.35), RUST.lerp(CREAM, 0.4)][rng.randi() % 4]
	var most := lerpf(170.0, 330.0, busy)
	if rng.randf() < 0.55: # one smooth column of glass under a dome
		r *= 0.84
		var column := _disc(0, up, up + most * 0.92, 0, r, [Color("3f9fa0"), Color("8f7fc0"), Color("4f93b0")][rng.randi() % 3])
		column.sides = 24
		column.rough = 5.0
		_disc(0, up, 16, 0, r + 5.0, CREAM, r + 3.0).sides = 20
		_disc(0, up + most * 0.92 - 4.0, up + most * 0.92, 0, r + 1.4, CREAM).sides = 24
		var cap := Solid.ball(_spot(0, up + most * 0.92, 0), r).painted(CHROME)
		cap.sides = 24
		parts.append(cap)
		return
	for n in 4:
		var tall: float = most * [0.44, 0.28, 0.17, 0.11][n]
		var s := _disc(0, up, up + tall, 0, r, paint)
		s.sides = 20
		s.rough = 4.0 # windows all round
		up += tall
		_disc(0, up - 3.0, up + 2.0, 0, r + 2.4, CHROME).sides = 20
		_disc(0, up - 5.4, up - 3.4, 0, r + 1.6, tone, -1.0, 1.0).sides = 20
		r *= 0.76
	_dome(Vector3(0, up, 0), r * 0.95, CHROME)
	_disc(0, up, up + 74.0, 0, 3.4, BRASS, 0.4)
	_lamp(Vector3(0, up + 75.0, 0), 3, SCARLET)


# The railway --------------------------------------------------------------------------------------------------------

## A stretch of track over a street, one chunk long.
func rail(avenue: bool) -> void:
	var top := Traffic.RAIL
	var tone := CYAN
	# `across` runs along the track here
	_box(0, top - 4.0, 0, Vector3(Station.SIDE * 0.5, 4, 4), CREAM)
	for side: float in [-1.0, 1.0]:
		_box(0, top - 1.0, side * 4.6, Vector3(Station.SIDE * 0.5, 1.0, 0.8), CHROME)
		_light(0, top - 6.0, side * 4.4, Vector3(Station.SIDE * 0.5, 0.6, 0.5), tone)
	for x: float in ([-178.0, 178.0] if avenue else [-178.0, -60.0, 60.0, 178.0]):
		_disc(x, -4, top - 8.0, 0, 6, CREAM, 4)
		_disc(x, 0, 5, 0, 10, COAL, 8)
		_disc(x, top - 18.0, top - 7.0, 0, 4, BRASS, 11)
	if avenue: # hung from an arch, so that the road stays open
		for side: float in [-9.0, 9.0]: # low enough for the buses to pass over it
			for k in 10:
				var a := PI * k / 10.0
				var b := PI * (k + 1) / 10.0
				_pipe(Vector3(cos(a) * 176.0, top + sin(a) * 18.0 - 6.0, side), Vector3(cos(b) * 176.0, top + sin(b) * 18.0 - 6.0, side), 2.4, CHROME)
