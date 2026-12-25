class_name StationWorks
extends RefCounted
## Everything built into and onto the battle station, from solid parts. Each kind is one
## function; Planets lists them with weights. In a trench every kind leaves a way
## through at least 90 m wide or high, wherever its moving parts are. No nodes: this runs
## on other threads.

const HULL := Color("858c96")
const DARK := Color("4b525d")
const PALE := Color("a9b0b8")
const RED := Color("9c4034")
const YELLOW := Color("c79a45")
const HOT := Color("ff5a38")
const COLD := Color("7fe4ff")
const WARM := Color("ffd8a0")
const TOP := 236.0 ## what fills a trench stays just below its rim

var site: Features.Site
var rng: RandomNumberGenerator
var parts: Array[Solid] = []
var room: float ## metres from the middle to the nearest wall
var wall: float ## and to a place well inside it


static func build(works: StationWorks, at: Features.Site, kinds: Dictionary, dice: RandomNumberGenerator) -> Surface.Obstacle:
	var kind := pick(kinds, dice)
	if kind == "":
		return null
	works.site = at
	works.rng = dice
	works.room = at.room
	works.wall = at.wall
	works.call("_" + kind)
	return Features.finish(kind, at.at, works.parts)


static func pick(kinds: Dictionary, dice: RandomNumberGenerator) -> String:
	var total := 0.0
	for weight: float in kinds.values():
		total += weight
	var left := dice.randf() * total
	for kind: String in kinds:
		left -= kinds[kind]
		if left <= 0.0:
			return kind
	return ""


# Tools --------------------------------------------------------------------------------------
# Places are metres aside from the middle, up from the foot and forward along the trench.

func _spot(aside: float, up: float, forward: float) -> Vector3:
	var middle := site.along * forward
	if room > 0.0 and absf(site.along.z) > 0.1: # along the bend
		var land: Station = site.land
		var z := site.at.z + middle.z
		middle.x = land.bend(z) - land.bend(site.at.z)
	return middle + site.across * aside + Vector3(0, up, 0)


## Which way things are turned there: x aside, y up, z forward.
func _turn(forward: float) -> Basis:
	if room > 0.0 and absf(site.along.z) > 0.1:
		var along: Vector3 = (site.land as Station).trench_way(site.at.z + site.along.z * forward)
		return Basis(Vector3.UP.cross(along), Vector3.UP, along)
	return Basis(site.across, Vector3.UP, site.along)


func _box(aside: float, up: float, forward: float, half: Vector3, color := HULL, glow := 0.0) -> Solid:
	var s := Solid.block(_spot(aside, up, forward), half, _turn(forward)).painted(color, 0.0, glow)
	parts.append(s)
	return s


## A box given by its edges: from left to right and from bottom to top.
func _slab(left: float, right: float, bottom: float, top: float, forward: float, thick: float, color := HULL) -> Solid:
	return _box((left + right) * 0.5, (bottom + top) * 0.5, forward, Vector3((right - left) * 0.5, (top - bottom) * 0.5, thick), color)


func _pipe(from: Vector3, to: Vector3, radius: float, color := HULL, glow := 0.0, end_radius := -1.0) -> Solid:
	var s := Solid.drum(_spot(from.x, from.y, from.z), _spot(to.x, to.y, to.z), radius, radius if end_radius < 0.0 else end_radius).painted(color, 0.0, glow)
	s.sides = 8 if radius > 6.0 else 6
	parts.append(s)
	return s


## A strip of light, too small to be solid by itself.
func _light(aside: float, up: float, forward: float, half: Vector3, color := WARM) -> Solid:
	return _box(aside, up, forward, half, color, 1.0).soft()


func _slide(aside: float, up: float, forward: float, pace: float, phase: float) -> Solid.Motion:
	var m := Solid.Motion.new()
	m.drift = _turn(0.0) * Vector3(aside, up, forward)
	m.pace = pace
	m.phase = phase
	return m


func _coin() -> float:
	return 1.0 if rng.randf() < 0.5 else -1.0


# In the trenches ------------------------------------------------------------------------------

## Girders from wall to wall, some high, some low.
func _beams() -> void:
	var heights := [42.0, 104.0, 160.0, 214.0]
	var last := -1
	for n in 4:
		var pick := rng.randi() % 4
		if pick == last:
			pick = (pick + 2) % 4
		last = pick
		var f := (n - 1.5) * 92.0
		var up: float = heights[pick]
		var thick := rng.randf_range(8, 13)
		_box(0, up, f, Vector3(wall, thick, thick), [HULL, PALE, DARK][n % 3])
		_box(0, up + thick + 2.0, f, Vector3(wall, 2.0, thick * 0.55), RED if n % 2 else DARK)
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 7.0), up, f, Vector3(8, thick + 7.0, thick + 6.0), DARK)
		_light(0, up - thick, f, Vector3(room * 0.7, 0.9, 1.6))


## Three frames of light in a row.
func _portal() -> void:
	var half := minf(74.0, room - 14.0)
	var aside := rng.randf_range(-1, 1) * (room - half - 14.0)
	var top := rng.randf_range(120, 165)
	var color: Color = [COLD, HOT, WARM][rng.randi() % 3]
	for n in 3:
		var f := (n - 1) * 105.0
		for side: float in [-1.0, 1.0]:
			_box(aside + side * (half + 8.0), top * 0.5, f, Vector3(8, top * 0.5, 9), HULL)
			_light(aside + side * half, top * 0.5, f, Vector3(1.0, top * 0.5, 2.5), color)
			_box(aside + side * (half + 8.0), 8, f, Vector3(13, 9, 15), DARK)
		_box(aside, top + 9.0, f, Vector3(half + 18.0, 9, 10), PALE)
		_light(aside, top, f, Vector3(half, 1.0, 2.5), color)
		_box(aside, top + 26.0, f, Vector3(half * 0.4, 9, 7), DARK)


## A wall right across, with one opening.
func _bulkhead() -> void:
	var left := -room
	var right := room
	var low := 0.0
	var high := TOP
	match rng.randi() % 4:
		0: # an upright slot
			var middle := rng.randf_range(-1, 1) * (room - 66.0)
			left = middle - 54.0
			right = middle + 54.0
		1: # a lying one
			low = rng.randf_range(12, 110)
			high = low + 74.0
		_: # a window
			var middle := rng.randf_range(-1, 1) * (room - 80.0)
			left = middle - 66.0
			right = middle + 66.0
			low = rng.randf_range(15, 85)
			high = low + 104.0
	const THICK := 13.0
	_slab(-wall, left, -12, TOP, 0, THICK)
	_slab(right, wall, -12, TOP, 0, THICK)
	if low > 0.0:
		_slab(left, right, -12, low, 0, THICK, DARK)
	if high < TOP:
		_slab(left, right, high, TOP, 0, THICK, DARK)
	# The rim of the opening: a light trim, so that it shows from afar
	for face: float in [-1.0, 1.0]:
		var f := face * (THICK + 1.0)
		for x: float in [left, right]:
			_light(x, (low + high) * 0.5, f, Vector3(1.6, (high - low) * 0.5, 1.0), COLD)
		_light((left + right) * 0.5, high, f, Vector3((right - left) * 0.5, 1.6, 1.0), COLD)
		if low > 0.0:
			_light((left + right) * 0.5, low, f, Vector3((right - left) * 0.5, 1.6, 1.0), COLD)
		for x: float in [-wall + 50.0, wall - 50.0]:
			if x < left - 24.0 or x > right + 24.0:
				_box(x, 118, face * (THICK + 4.0), Vector3(8, 116, 5), RED)


## Blast doors: two leaves whose gap wanders, or opens and closes.
func _doors() -> void:
	var pace := rng.randf_range(0.7, 1.1)
	var phase := rng.randf() * TAU
	var together := rng.randf() < 0.5
	var travel := minf(62.0, room - 60.0)
	var gap := 58.0 if together else 58.0 + travel * 0.5
	for side: float in [-1.0, 1.0]:
		var how := _slide(travel if together else travel * 0.5 * side, 0, 0, pace, phase)
		var from := side * gap
		var to := side * (wall + travel)
		_slab(minf(from, to), maxf(from, to), 4, TOP - 14.0, 0, 10, PALE).moving(how)
		_box(from + side * 5.0, TOP * 0.5 - 5.0, 0, Vector3(5, TOP * 0.5 - 10.0, 13), RED).moving(how)
		_light(from - side * 0.4, TOP * 0.5 - 5.0, 0, Vector3(1.0, TOP * 0.5 - 12.0, 5), HOT).moving(how)
		for up: float in [50.0, 110.0, 170.0]:
			_slab(minf(from + side * 14.0, to), maxf(from + side * 14.0, to), up - 6.0, up + 6.0, 0, 14, DARK).moving(how)
	for f: float in [-20.0, 20.0]: # the rails they run in
		_box(0, TOP - 2.0, f, Vector3(wall, 9, 5), DARK)
		_box(0, 1, f, Vector3(wall, 4, 5), DARK)


## Towers to weave between.
func _pylons() -> void:
	var side := _coin()
	for n in 5:
		var f := (n - 2) * 82.0
		var aside := side * minf(rng.randf_range(38, 58), room - 32.0)
		side = -side
		var tall := rng.randf_range(150, 226)
		_pipe(Vector3(aside, -12, f), Vector3(aside, tall, f), 14, HULL, 0.0, 9)
		_pipe(Vector3(aside, -10, f), Vector3(aside, 22, f), 21, DARK, 0.0, 17)
		for up: float in [0.38, 0.7]:
			_pipe(Vector3(aside, tall * up, f), Vector3(aside, tall * up + 5.0, f), 16, DARK)
			_pipe(Vector3(aside, tall * up + 5.0, f), Vector3(aside, tall * up + 7.0, f), 14.6, WARM, 1.0).soft()
		_pipe(Vector3(aside, tall, f), Vector3(aside, tall + 4.0, f), 10, HOT, 1.0, 6)


## Walls that reach in from the left and the right by turns.
func _baffles() -> void:
	var side := _coin()
	for n in 3:
		var f := (n - 1) * 175.0
		var tall := TOP if n == 1 else rng.randf_range(120, TOP)
		var from := side * minf(42.0, room * 0.3)
		var to := side * wall
		_slab(minf(from, to), maxf(from, to), -12, tall, f, 9, [HULL, PALE][n % 2])
		_box(from, tall * 0.5, f, Vector3(4, tall * 0.5, 13), YELLOW)
		_light(from - side * 4.4, tall * 0.5, f, Vector3(0.9, tall * 0.48, 4), HOT)
		for up: float in [0.25, 0.55, 0.85]:
			_slab(minf(from + side * 8.0, to), maxf(from + side * 8.0, to), tall * up - 5.0, tall * up + 5.0, f, 13, DARK)
		side = -side


## Bundles of pipes from wall to wall, with valves.
func _pipes() -> void:
	var levels := [48.0, 118.0, 188.0]
	levels.append(levels.pop_at(rng.randi() % 3))
	for n in 3:
		var f := (n - 1) * 115.0
		var up: float = levels[n]
		for k in 3:
			var r: float = [8.0, 5.5, 6.5][k]
			var at := Vector2([-13.0, 0.0, 13.0][k], [0.0, 10.0, -2.0][k])
			_pipe(Vector3(-wall, up + at.y, f + at.x), Vector3(wall, up + at.y, f + at.x), r, [HULL, RED, PALE][k])
		for side: float in [-1.0, 1.0]:
			_box(side * room * 0.55, up + 3.0, f, Vector3(5, 15, 23), DARK)
			_light(side * room * 0.55, up + 3.0, f, Vector3(5.6, 2, 6), WARM)
		var x := _coin() * (room - 16.0)
		_pipe(Vector3(x, up, f), Vector3(x, -10 if n % 2 else TOP, f), 7, YELLOW)


## A great cable down the middle of the trench. Fly beside, over or under it.
func _conduit() -> void:
	var up := rng.randf_range(92, 128)
	for n in 4: # short pieces follow the bend
		_pipe(Vector3(0, up, (n - 2) * 92.0), Vector3(0, up, (n - 1) * 92.0), 15, DARK)
		_pipe(Vector3(0, up, (n - 2) * 92.0 + 20.0), Vector3(0, up, (n - 1) * 92.0 - 20.0), 16, COLD, 0.85).soft()
	for n in 5:
		var f := (n - 2) * 92.0
		_pipe(Vector3(0, up, f - 6.0), Vector3(0, up, f + 6.0), 25, HULL)
		_pipe(Vector3(0, up, f - 2.0), Vector3(0, up, f + 2.0), 28, RED)
		if n % 2 == 0:
			_box(0, up * 0.5 - 6.0, f, Vector3(5, up * 0.5 - 6.0, 7), HULL)
			_box(0, 3, f, Vector3(14, 6, 16), DARK)


## A stretch with a roof, ribs and lamps.
func _tunnel() -> void:
	var up := rng.randf_range(118, 145)
	for n in 4:
		var f := (n - 1.5) * 95.0
		_box(0, up + 14.0, f, Vector3(wall, 13, 48.5), HULL)
		_box(0, up + 32.0, f, Vector3(room * 0.4, 6, 30), DARK)
		for side: float in [-1.0, 1.0]:
			_light(side * room * 0.45, up + 0.4, f, Vector3(3, 0.9, 36), WARM)
			_light(side * (room - 1.0), 46, f, Vector3(1.4, 1.6, 34), COLD)
	for n in 5:
		var f := (n - 2) * 92.0
		_box(0, up - 5.0, f, Vector3(wall, 8, 6), DARK)
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 6.0), up * 0.5, f, Vector3(8, up * 0.5, 7), DARK)
			var brace := _box(side * (room - 20.0), up - 18.0, f, Vector3(22, 5, 5), DARK)
			brace.basis = _turn(f) * Basis(Vector3.BACK, -side * 0.8)
	for f: float in [-186.0, 186.0]:
		_box(0, up + 8.0, f, Vector3(wall, 5, 3), RED)


## Containers hanging from bridges, swinging from side to side.
func _crane() -> void:
	for n in 2:
		var f := (n - 0.5) * 150.0
		var low := 78.0 + 70.0 * n
		var how := _slide(minf(66.0, room - 44.0), 0, 0, rng.randf_range(0.6, 0.95), rng.randf() * TAU)
		_box(0, 226, f - 9.0, Vector3(wall, 7, 4), YELLOW)
		_box(0, 226, f + 9.0, Vector3(wall, 7, 4), YELLOW)
		_box(0, 214, f, Vector3(13, 7, 17), DARK).moving(how)
		for x: float in [-16.0, 16.0]:
			for z: float in [-9.0, 9.0]:
				_pipe(Vector3(x * 0.5, 210, f + z), Vector3(x, low + 15.0, f + z), 1.0, DARK).moving(how)
		_box(0, low, f, Vector3(27, 15, 14), RED if n else HULL).moving(how)
		for x: float in [-26.0, 0.0, 26.0]:
			_box(x, low, f, Vector3(2.5, 16.5, 15.5), DARK).moving(how)
		_light(0, low - 15.5, f, Vector3(20, 0.8, 2), HOT).moving(how)


## Beams of light that sweep the trench. They burn, but do not stop a ship.
func _lasers() -> void:
	for n in 4:
		var f := (n - 1.5) * 88.0
		var upright := rng.randf() < 0.4
		var pace := rng.randf_range(0.8, 1.3)
		var phase := rng.randf() * TAU
		if upright:
			var how := _slide(room - 20.0, 0, 0, pace, phase)
			_pipe(Vector3(0, 0, f), Vector3(0, 224, f), 2.0, HOT, 1.0).soft().moving(how).burns = true
			_box(0, 226, f, Vector3(9, 6, 9), DARK).moving(how)
			_box(0, 232, f, Vector3(wall, 4, 12), HULL)
			_box(0, 0, f, Vector3(9, 5, 9), DARK).moving(how)
		else:
			var how := _slide(0, 85, 0, pace, phase)
			_pipe(Vector3(-room + 6.0, 118, f), Vector3(room - 6.0, 118, f), 2.0, HOT, 1.0).soft().moving(how).burns = true
			for side: float in [-1.0, 1.0]:
				_box(side * (room - 5.0), 118, f, Vector3(7, 8, 8), DARK).moving(how)
				_box(side * (room + 2.0), 118, f, Vector3(6, 112, 11), HULL)


## A slow fan as wide as the trench. Pass between its blades.
func _fan() -> void:
	var how := Solid.Motion.new()
	how.hub = _spot(0, 122, 0)
	how.axle = _turn(0.0).z
	how.spin = rng.randf_range(0.4, 0.75) * _coin()
	how.phase = rng.randf() * TAU
	var long := minf(room - 8.0, 116.0)
	for n in 3:
		var way := Vector3.UP.rotated(Vector3.BACK, TAU * n / 3.0)
		var middle := Vector3(0, 122, 0) + way * (long * 0.5 + 6.0)
		var blade := _box(middle.x, middle.y, 0, Vector3(11, long * 0.5 - 5.0, 4), PALE).moving(how)
		blade.basis = _turn(0.0) * Basis(Vector3.BACK, TAU * n / 3.0) * Basis(Vector3.UP, 0.45)
		var tip := Vector3(0, 122, 0) + way * (long - 6.0)
		var end := _box(tip.x, tip.y, 0, Vector3(13, 5, 6), HOT, 1.0).moving(how)
		end.basis = _turn(0.0) * Basis(Vector3.BACK, TAU * n / 3.0)
	_pipe(Vector3(0, 122, -16), Vector3(0, 122, 12), 16, DARK, 0.0, 19)
	_pipe(Vector3(0, 122, -18), Vector3(0, 122, -16), 9, HOT, 1.0)
	_pipe(Vector3(0, 122, 16), Vector3(0, TOP, 16), 6, DARK)
	_box(0, TOP - 4.0, 16, Vector3(wall, 8, 8), HULL)
	for side: float in [-1.0, 1.0]:
		_box(side * (room - 1.0), 118, 16, Vector3(6, 116, 9), HULL)
		_light(side * (room - 7.4), 118, 16, Vector3(0.8, 100, 2), HOT)


## Accelerator rings to thread.
func _rings() -> void:
	var aside := 0.0
	var up := rng.randf_range(98, 125)
	for n in 4:
		var f := (n - 1.5) * 98.0
		aside = clampf(aside + rng.randf_range(-24, 24), -room + 82.0, room - 82.0) if room > 90.0 else 0.0
		up = clampf(up + rng.randf_range(-14, 14), 84, 145)
		for k in 8:
			var a := TAU * (k + 0.5) / 8.0
			var b := TAU * (k + 1.5) / 8.0
			var from := Vector3(aside + cos(a) * 70.0, up + sin(a) * 70.0, f)
			var to := Vector3(aside + cos(b) * 70.0, up + sin(b) * 70.0, f)
			_pipe(from, to, 6.5, HULL if k % 2 else PALE)
			_pipe(from + Vector3((aside - from.x) * 0.09, (up - from.y) * 0.09, 0), to + Vector3((aside - to.x) * 0.09, (up - to.y) * 0.09, 0), 2.0, COLD, 1.0).soft()
		_box(aside, (up - 72.0) * 0.5, f, Vector3(9, maxf((up - 72.0) * 0.5, 4.0), 9), DARK)


## Rams that rise from the floor and sink again.
func _pistons() -> void:
	var side := _coin()
	for n in 5:
		var f := (n - 2) * 80.0
		var aside := side * minf(48.0, room - 40.0)
		side = -side
		var how := _slide(0, 72, 0, rng.randf_range(0.9, 1.4), rng.randf() * TAU)
		_pipe(Vector3(aside, -130, f), Vector3(aside, 88, f), 12, PALE).moving(how)
		_box(aside, 96, f, Vector3(19, 9, 19), HULL).moving(how)
		_light(aside, 86.5, f, Vector3(15, 1.0, 15), HOT).moving(how)
		_box(aside, 4, f, Vector3(23, 8, 23), DARK)


## A glowing core hung in the middle.
func _reactor() -> void:
	var r := minf(44.0, room - 64.0)
	var up := rng.randf_range(118, 140)
	var ball := Solid.ball(_spot(0, up, 0), r).painted(DARK)
	ball.sides = 12
	parts.append(ball)
	_pipe(Vector3(0, up - 9.0, 0), Vector3(0, up + 9.0, 0), r + 2.0, COLD, 1.0)
	for y: float in [-15.0, 15.0]:
		_pipe(Vector3(0, up + y - 3.0, 0), Vector3(0, up + y + 3.0, 0), r + 4.5, HULL)
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(side * (r - 4.0), up, 0), Vector3(side * wall, up, 0), 7, HULL)
		_pipe(Vector3(side * (r + 16.0), up, 0), Vector3(side * (r + 22.0), up, 0), 12, RED)
		_box(side * (room - 6.0), up, 0, Vector3(9, 24, 24), DARK)
	_pipe(Vector3(0, up + r - 6.0, 0), Vector3(0, TOP, 0), 5, HULL)
	_box(0, TOP - 2.0, 0, Vector3(wall, 7, 9), HULL)


## Long antennas that stick out of both walls.
func _spikes() -> void:
	var side := _coin()
	for n in 9:
		var f := (n - 4) * 46.0
		var up := rng.randf_range(35, 215)
		var long := minf(rng.randf_range(80, 118), room * 0.8)
		_pipe(Vector3(side * wall, up, f), Vector3(side * (room - long), up, f), 12, [HULL, PALE][n % 2], 0.0, 2.5)
		_pipe(Vector3(side * (room - long * 0.45), up, f), Vector3(side * (room - long * 0.5), up, f), 11, RED)
		parts.append(Solid.ball(_spot(side * (room - long - 1.0), up, f), 4.0).painted(HOT, 0.0, 1.0))
		_box(side * (room - 3.0), up, f, Vector3(6, 16, 16), DARK)
		side = -side


## Stacked containers on the floor, and a lifter on its rounds.
func _cargo() -> void:
	for n in 11:
		var f := (n - 5) * 36.0
		var aside := rng.randf_range(-1, 1) * (room - 22.0)
		for k in rng.randi_range(1, 4):
			var color: Color = [HULL, RED, YELLOW, PALE, DARK][rng.randi() % 5]
			_box(aside + rng.randf_range(-3, 3), 8.0 + k * 15.0, f, Vector3(17, 7.2, 9), color)
	for n in 2:
		var how := _slide(0, 0, 120, rng.randf_range(0.45, 0.7), rng.randf() * TAU)
		var x := (n - 0.5) * room * 0.9
		var up := rng.randf_range(100, 170)
		_box(x, up, 0, Vector3(15, 6, 22), YELLOW).moving(how)
		_box(x, up - 12.0, 0, Vector3(11, 7, 17), HULL).moving(how)
		_light(x, up + 6.4, 0, Vector3(10, 0.8, 3), HOT).moving(how)
		for z: float in [-20.0, 20.0]:
			_pipe(Vector3(x - 21.0, up, z), Vector3(x + 21.0, up, z), 5, DARK).moving(how)


## A train on its rail.
func _tram() -> void:
	var side := _coin() * minf(46.0, room - 46.0)
	var up := rng.randf_range(86, 130)
	for n in 5:
		var f := (n - 2) * 92.0
		_box(side, up * 0.5 - 4.0, f, Vector3(5, up * 0.5, 7), HULL)
		_box(side, 2, f, Vector3(13, 6, 14), DARK)
		if n < 4:
			_box(side, up, f + 46.0, Vector3(6, 4, 47), DARK)
			_light(side, up - 4.4, f + 46.0, Vector3(1.4, 0.7, 40), COLD)
	var how := _slide(0, 0, 105, 0.55, rng.randf() * TAU)
	for n in 3:
		var f := (n - 1) * 44.0
		_box(side, up + 14.0, f, Vector3(11, 9, 20), PALE).moving(how)
		_box(side, up + 24.0, f, Vector3(7, 2, 15), RED).moving(how)
		_light(side, up + 16.0, f, Vector3(11.4, 2.0, 16), WARM).moving(how)


## A wall down the middle: choose a side.
func _divider() -> void:
	var tall := TOP if room > 115.0 else 105.0
	for n in 4:
		var f := (n - 1.5) * 88.0
		_box(0, tall * 0.5 - 6.0, f, Vector3(8, tall * 0.5 + 6.0, 44.6), [HULL, PALE][n % 2])
		_box(0, tall * 0.3, f, Vector3(12, 5, 44.6), DARK)
		_box(0, tall * 0.75, f, Vector3(11, 4, 44.6), RED)
		for side: float in [-1.0, 1.0]:
			_light(side * 8.4, tall * 0.52, f, Vector3(0.7, 1.4, 38), WARM)
	for f: float in [-178.0, 178.0]:
		_pipe(Vector3(0, -12, f), Vector3(0, tall, f), 12, YELLOW)
		_pipe(Vector3(0, tall, f), Vector3(0, tall + 4.0, f), 10, HOT, 1.0)


## Thin walkways and slack cables at many heights.
func _catwalks() -> void:
	var levels := [38.0, 112.0, 184.0, 112.0, 38.0]
	if rng.randf() < 0.5:
		levels = [184.0, 112.0, 38.0, 112.0, 184.0]
	for n in 5:
		var f := (n - 2) * 74.0
		var up: float = levels[n] + rng.randf_range(-8, 8)
		_box(0, up, f, Vector3(wall, 1.8, 7), HULL)
		for z: float in [-6.5, 6.5]:
			_box(0, up + 7.0, f + z, Vector3(wall, 0.7, 0.7), YELLOW)
			for k in 7:
				_box((k - 3) * room / 3.2, up + 4.0, f + z, Vector3(0.7, 3.4, 0.7), YELLOW)
		for side: float in [-1.0, 1.0]:
			_box(side * (room - 4.0), up + 4.0, f, Vector3(7, 14, 12), DARK)
			_light(side * (room - 11.4), up + 8.0, f, Vector3(0.6, 4, 4), WARM)
		_light(0, up - 2.2, f, Vector3(room * 0.6, 0.6, 1.2), COLD)


# On the plains -----------------------------------------------------------------------------------

## A dish that never stops turning.
func _dish() -> void:
	var tall := rng.randf_range(55, 95)
	_box(0, 8, 0, Vector3(30, 14, 30), DARK)
	_pipe(Vector3(0, 0, 0), Vector3(0, tall, 0), 17, HULL, 0.0, 11)
	_pipe(Vector3(0, tall * 0.6, 0), Vector3(0, tall * 0.6 + 3.0, 0), 15.5, WARM, 1.0).soft()
	var how := Solid.Motion.new()
	how.hub = _spot(0, tall, 0)
	how.spin = rng.randf_range(0.35, 0.7) * _coin()
	_box(0, tall + 6.0, 0, Vector3(14, 8, 12), DARK).moving(how)
	var dish := _pipe(Vector3(0, tall + 22.0, 8), Vector3(0, tall + 34.0, 26), 12, PALE, 0.0, 48).moving(how)
	dish.sides = 14
	_pipe(Vector3(0, tall + 32.0, 24), Vector3(0, tall + 50.0, 52), 1.6, DARK).moving(how)
	parts.append(Solid.ball(_spot(0, tall + 51.0, 54), 4.5).painted(HOT, 0.0, 1.0).moving(how))


## Two shield globes on a command tower.
func _shield_domes() -> void:
	_box(0, 30, 0, Vector3(62, 34, 34), HULL)
	_box(0, 76, 0, Vector3(26, 20, 24), DARK)
	_box(0, 104, 4, Vector3(74, 12, 22), PALE)
	_light(0, 105, -18.4, Vector3(66, 2.4, 0.8), WARM)
	_box(0, 120, 6, Vector3(20, 6, 14), HULL)
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(side * 48.0, 114, 6), Vector3(side * 48.0, 126, 6), 8, DARK)
		var ball := Solid.ball(_spot(side * 48.0, 142, 6), 20).painted(PALE)
		ball.sides = 12
		parts.append(ball)
		_pipe(Vector3(side * 48.0, 140, 6), Vector3(side * 48.0, 144, 6), 21, COLD, 1.0)
	_pipe(Vector3(0, 124, 6), Vector3(0, 178, 6), 2.5, DARK, 0.0, 0.8)


## Two towers with a bridge on top.
func _gate() -> void:
	var tall := rng.randf_range(120, 150)
	for side: float in [-1.0, 1.0]:
		_box(side * 88.0, tall * 0.5, 0, Vector3(17, tall * 0.5 + 8.0, 22), HULL)
		_box(side * 88.0, 14, 0, Vector3(25, 18, 30), DARK)
		_light(side * 70.4, tall * 0.5, 0, Vector3(0.8, tall * 0.4, 3), COLD)
		_box(side * 88.0, tall + 18.0, 0, Vector3(11, 12, 14), RED)
	_box(0, tall, 0, Vector3(90, 11, 14), PALE)
	_light(0, tall - 11.4, 0, Vector3(66, 0.8, 3), COLD)


## A heavy gun that keeps watch.
func _gun_tower() -> void:
	var tall := rng.randf_range(50, 100)
	_box(0, tall * 0.5, 0, Vector3(21, tall * 0.5 + 6.0, 21), HULL)
	_box(0, 10, 0, Vector3(34, 14, 34), DARK)
	_box(0, tall * 0.72, 0, Vector3(23, 4, 23), RED)
	var how := Solid.Motion.new()
	how.hub = _spot(0, tall, 0)
	how.spin = rng.randf_range(0.15, 0.35) * _coin()
	how.phase = rng.randf() * TAU
	_pipe(Vector3(0, tall + 4.0, 0), Vector3(0, tall + 12.0, 0), 20, DARK).moving(how)
	_box(0, tall + 22.0, 0, Vector3(20, 12, 24), PALE).moving(how)
	for side: float in [-1.0, 1.0]:
		_pipe(Vector3(side * 9.0, tall + 24.0, 20), Vector3(side * 9.0, tall + 38.0, 92), 4, DARK, 0.0, 3).moving(how)
		_pipe(Vector3(side * 9.0, tall + 36.0, 82), Vector3(side * 9.0, tall + 38.4, 94), 5.5, HULL).moving(how)


## A thicket of antennas.
func _masts() -> void:
	for n in 8:
		var a := TAU * n / 8.0 + rng.randf_range(-0.2, 0.2)
		var far := rng.randf_range(20, 110)
		var x := cos(a) * far
		var z := sin(a) * far
		var tall := rng.randf_range(80, 210)
		_box(x, 6, z, Vector3(9, 14, 9), DARK)
		_pipe(Vector3(x, 0, z), Vector3(x, tall, z), 4.5, HULL, 0.0, 1.6)
		_box(x, tall * 0.6, z, Vector3(12, 1.2, 1.2), PALE)
		_box(x, tall * 0.75, z, Vector3(1.2, 1.2, 8), PALE)
		parts.append(Solid.ball(_spot(x, tall, z), 3.0).painted(HOT, 0.0, 1.0))


## A hangar, open at both ends.
func _hangar() -> void:
	for n in 3:
		var f := (n - 1) * 68.0
		_box(0, 96, f, Vector3(98, 14, 34.4), HULL)
		_box(0, 114, f, Vector3(50, 5, 24), DARK)
		for side: float in [-1.0, 1.0]:
			_box(side * 84.0, 40, f, Vector3(14, 44, 34.4), HULL)
			_light(side * 69.6, 34, f, Vector3(0.7, 2, 28), WARM)
			_light(side * 34.0, 81.6, f, Vector3(4, 0.7, 28), WARM)
	for f: float in [-102.0, 102.0]:
		_box(0, 84, f, Vector3(72, 4, 3), YELLOW)
		for side: float in [-1.0, 1.0]:
			_box(side * 70.0, 40, f, Vector3(4, 44, 3), YELLOW)


## A round pad on a stalk, with someone parked on it.
func _landing_pad() -> void:
	var up := rng.randf_range(55, 85)
	_pipe(Vector3(0, 0, 0), Vector3(0, up, 0), 22, DARK, 0.0, 14)
	var pad := _pipe(Vector3(0, up, 0), Vector3(0, up + 9.0, 0), 50, HULL, 0.0, 62)
	pad.sides = 12
	var edge := _pipe(Vector3(0, up + 9.0, 0), Vector3(0, up + 10.5, 0), 63, COLD, 1.0)
	edge.sides = 12
	var deck := _pipe(Vector3(0, up + 9.2, 0), Vector3(0, up + 12.0, 0), 58, DARK)
	deck.sides = 12
	_box(0, up + 18.0, 4, Vector3(7, 5, 16), PALE)
	for side: float in [-1.0, 1.0]:
		var wing := _box(side * 15.0, up + 24.0, 6, Vector3(1.4, 14, 13), PALE)
		wing.basis = wing.basis * Basis(Vector3.BACK, side * 0.35)
	_box(38, up + 24.0, -30, Vector3(9, 14, 9), HULL)
	_light(38, up + 32.0, -39.4, Vector3(6, 2, 0.6), WARM)


## A line of small guns along the trench.
func _turret_row() -> void:
	for n in 5:
		var f := (n - 2) * 58.0
		var tall := 24.0 + 10.0 * (n % 2)
		_box(0, tall * 0.5, f, Vector3(13, tall * 0.5 + 6.0, 13), HULL)
		_pipe(Vector3(0, tall, f), Vector3(0, tall + 12.0, f), 11, DARK, 0.0, 8)
		for side: float in [-1.0, 1.0]:
			_pipe(Vector3(side * 4.0, tall + 8.0, f), Vector3(side * 4.0, tall + 22.0, f - 30.0), 1.8, PALE)
		_light(0, tall - 6.0, f, Vector3(13.4, 1.0, 13.4), HOT)
