class_name MineWorks
extends RefCounted
## The machines of the mined moon, its crystals and what they woke, made of Solids. The same
## rule as for RockFeatures: always leave a way through at least 90 m wide, whatever moves.
## Machines are yellow, red and white, so that they stand out from the green land.

const KINDS: Array[String] = ["drill", "drills", "digger", "excavator", "blast", "ore_train", "conveyors", "smelter",
	"rams", "haulers", "gantry", "geode", "silos", "maw"]

const YELLOW := Color("f4b52e")
const ORANGE := Color("f0772e")
const STEEL := Color("5a636e")
const DARK := Color("363d47")
const PALE := Color("e8e4d8")
const RED := Color("ff4636")
const LAMP := Color("ffe0a0")
const ORE := Color("5dffa4")
const MOLTEN := Color("ff8a22")
const GEMS: Array[Color] = [Color("4df5a0"), Color("5ce8e0"), Color("b48cff")]
const FLESH := Color("e0607e")
const SKIN := Color("b83c74")
const TOOTH := Color("f2e8cc")

const BREACH := 34.0 ## half the width of the hole that is blown open
const BLOW_AFTER := 1.0 ## seconds from the siren to the blast


static func make(kind: String, site: Features.Site, rng: RandomNumberGenerator) -> Array[Solid]:
	if site.room <= 0.0 and not Landmarks._level(site, 70.0):
		return []
	var out: Array[Solid] = []
	match kind:
		"drill": _drill(out, site, 0.0, rng.randf_range(-0.2, 0.2) * site.room, 1.0, rng)
		"drills": _drills(out, site, rng)
		"digger": _digger(out, site, rng)
		"excavator": _excavator(out, site, rng)
		"blast": _blast(out, site, rng)
		"ore_train": _ore_train(out, site, rng)
		"conveyors": _conveyors(out, site, rng)
		"smelter": _smelter(out, site, rng)
		"rams": _rams(out, site, rng)
		"haulers": _haulers(out, site, rng)
		"gantry": _gantry(out, site, rng)
		"geode": _geode(out, site, rng)
		"silos": _silos(out, site, rng)
		"maw": _maw(out, site, rng)
	return out


# Pieces -------------------------------------------------------------------------------------------

static func _box(out: Array[Solid], middle: Vector3, half: Vector3, turned: Basis, color: Color, light := 0.0, by: Solid.Motion = null) -> Solid:
	var s := Solid.block(middle, half, turned).painted(color, 0.0, light).moving(by)
	out.append(s)
	return s


static func _beam(out: Array[Solid], from: Vector3, to: Vector3, thick: float, color: Color, by: Solid.Motion = null) -> Solid:
	var s := Landmarks._beam(from, to, thick, color).moving(by)
	out.append(s)
	return s


static func _drum(out: Array[Solid], from: Vector3, to: Vector3, ra: float, rb: float, color: Color, by: Solid.Motion = null, sides := 10) -> Solid:
	var s := Solid.drum(from, to, ra, rb).painted(color).moving(by)
	s.sides = sides
	out.append(s)
	return s


static func _light(out: Array[Solid], at: Vector3, size: float, color: Color, by: Solid.Motion = null) -> void:
	var s := Solid.ball(at, size).painted(color, 0.0, 1.0).soft().moving(by)
	s.sides = 6
	out.append(s)


static func _turned(across: Vector3) -> Basis:
	return Basis(across, Vector3.UP, across.cross(Vector3.UP))


## Where a wall has risen to a height, or a place to stand on the plains.
static func _wall(cut: RockFeatures.Cut, side: float, high: float) -> float:
	return cut.edge(side, high) if cut.site.room > 0.0 else side * 118.0


static func _side(rng: RandomNumberGenerator) -> float:
	return -1.0 if rng.randf() < 0.5 else 1.0


## Goes on for ever in one direction: whatever hangs on it must repeat every `step` metres.
static func _running(way: Vector3, step: float, speed: float, phase: float) -> Solid.Motion:
	var m := Solid.Motion.new()
	m.course = way * step * 0.5
	m.pace = speed / step * TAU
	m.phase = phase
	m.lively = true
	return m


# Drills --------------------------------------------------------------------------------------------

## A drill as thick as a tower, hanging from a derrick across the canyon. It goes up and down;
## while it is up one can fly below it, and there is room beside it at any time.
static func _drill(out: Array[Solid], site: Features.Site, forward: float, aside: float, size: float, rng: RandomNumberGenerator, phase := -1.0) -> void:
	var cut := RockFeatures.Cut.new(site, forward)
	var turned := _turned(cut.across)
	var high := 206.0
	var left := _wall(cut, -1.0, 165.0) - 10.0
	var right := _wall(cut, 1.0, 165.0) + 10.0
	var foot := cut.foot(aside)
	# The derrick: a double beam from wall to wall on legs, and a tower on it
	for z: float in [-15.0, 15.0]:
		_beam(out, cut.flat(left, high, z), cut.flat(right, high, z), 5.0, YELLOW)
	for n in 5:
		var x := lerpf(left, right, (n + 0.5) / 5.0)
		_beam(out, cut.flat(x - 12.0, high, -15.0), cut.flat(x + 12.0, high, 15.0), 2.2, STEEL)
	for x: float in [left, right]:
		for z: float in [-1.0, 1.0]:
			_beam(out, cut.foot(x + signf(x) * 6.0, -6.0, z * 30.0), cut.flat(x, high, z * 15.0), 4.2, STEEL)
	var top := cut.flat(aside, high + 88.0)
	for x: float in [-1.0, 1.0]:
		for z: float in [-1.0, 1.0]:
			_beam(out, cut.flat(aside + x * 20.0, high, z * 15.0), top + cut.across * x * 6.0 + cut.along * z * 6.0, 2.6, ORANGE)
	_box(out, top, Vector3(9, 5, 9), turned, DARK)
	_light(out, top + Vector3(0, 9, 0), 4.0, RED)
	for x: float in [-30.0, 30.0]:
		_light(out, cut.flat(aside + x, high - 7.0, 15.0), 3.0, LAMP)
		_light(out, cut.flat(aside + x, high - 7.0, -15.0), 3.0, LAMP)
	# What goes up and down, turning
	var rise := Solid.Motion.new()
	rise.drift = Vector3(0, 52, 0)
	rise.pace = rng.randf_range(0.75, 0.95)
	rise.phase = rng.randf() * TAU if phase < 0.0 else phase
	var turning := Solid.Motion.new()
	turning.rides = rise
	turning.hub = foot
	turning.spin = 2.6
	var tip := foot + Vector3(0, 50.0, 0) # half way: it goes from the ground to 100 m up
	var wide := 27.0 * size
	var collar := tip + Vector3(0, 66.0 * size, 0)
	_drum(out, tip, collar, 3.0, wide, STEEL, turning, 12)
	_drum(out, collar, collar + Vector3(0, 13, 0), wide * 1.1, wide * 1.1, YELLOW, turning, 12)
	_drum(out, collar + Vector3(0, 13, 0), collar + Vector3(0, 28, 0), wide * 0.8, 10.0 * size, DARK, turning, 12)
	_drum(out, collar + Vector3(0, 26, 0), collar + Vector3(0, 150, 0), 8.0 * size, 8.0 * size, PALE, turning, 8)
	for turn in 2: # the cutting edge winds up around it
		var last := Vector3.ZERO
		for n in 9:
			var t := n / 8.0
			var a := t * TAU * 1.25 + turn * PI
			var p := tip.lerp(collar, t) + (cut.across * cos(a) + cut.along * sin(a)) * lerpf(3.0, wide, t)
			if n > 0:
				_beam(out, last, p, 3.4 * size, YELLOW if turn else ORANGE, turning)
			last = p
	# The hole it has made, with ore glowing in it
	for n in 9:
		var a := TAU * n / 9.0
		var p := foot + (cut.across * cos(a) + cut.along * sin(a)) * wide * 1.35
		p.y = site.ground(p)
		out.append(Solid.ball(p, rng.randf_range(7, 11) * size))
	var pool := _drum(out, foot - Vector3(0, 6, 0), foot + Vector3(0, 1.5, 0), wide * 1.2, wide * 1.2, ORE).soft()
	pool.glow = 0.9


## Three of them in a row, taking turns.
static func _drills(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var first := rng.randf() * TAU
	for n in 3:
		_drill(out, site, (n - 1) * 128.0, side * site.room * 0.42, 0.72, rng, first + n * TAU / 3.0)
		side = -side


# Machines that dig ---------------------------------------------------------------------------------

## A wheel without a hub, as tall as the canyon is deep in places, with buckets all around it. It
## turns between two towers, and the way is right through its middle.
static func _digger(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	const ROUND := 82.0
	const TEETH := 10
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var hub := cut.foot(0.0, ROUND - 4.0)
	var wheel := Solid.Motion.new()
	wheel.hub = hub
	wheel.axle = cut.along
	wheel.spin = _side(rng) * 0.34
	for n in 20:
		var a := TAU * n / 20.0
		var b := TAU * (n + 1) / 20.0
		var p := hub + (cut.across * cos(a) + Vector3.UP * sin(a)) * ROUND
		var q := hub + (cut.across * cos(b) + Vector3.UP * sin(b)) * ROUND
		for z: float in [-9.0, 9.0]:
			_beam(out, p + cut.along * z, q + cut.along * z, 4.0, YELLOW if n % 2 else ORANGE, wheel)
	for n in TEETH:
		var a := TAU * n / TEETH
		var way := cut.across * cos(a) + Vector3.UP * sin(a)
		var round_ := cut.along.cross(way)
		_box(out, hub + way * (ROUND + 7.0), Vector3(9, 9, 13), Basis(round_, way, round_.cross(way)), STEEL, 0.0, wheel)
		_box(out, hub + way * (ROUND + 14.0) + round_ * 8.0, Vector3(3, 6, 12), Basis(round_, way, round_.cross(way)), PALE, 0.0, wheel)
		if n % 2: # some reach inward
			_box(out, hub + way * (ROUND - 9.0), Vector3(6, 8, 9), Basis(round_, way, round_.cross(way)), DARK, 0.0, wheel)
			_light(out, hub + way * (ROUND - 18.5), 2.6, ORE, wheel)
	# The towers it runs between, and the machine house over it
	for side: float in [-1.0, 1.0]:
		var x := side * (ROUND + 27.0)
		for z: float in [-26.0, 26.0]:
			_beam(out, cut.foot(x + side * 8.0, -8.0, z), cut.flat(x, hub.y + ROUND + 26.0, z * 0.6), 5.0, STEEL)
		_box(out, cut.flat(x, hub.y, 0.0), Vector3(8, 15, 24), turned, YELLOW)
		_box(out, cut.flat(x - side * 8.5, hub.y + 6.0, 0.0), Vector3(0.8, 3, 19), turned, LAMP, 1.0).soft()
		_light(out, cut.flat(x, hub.y + ROUND + 34.0, 0.0), 4.0, RED)
	var top := hub.y + ROUND + 26.0
	for z: float in [-16.0, 16.0]:
		_beam(out, cut.flat(-ROUND - 27.0, top, z), cut.flat(ROUND + 27.0, top, z), 4.4, YELLOW)
	_box(out, cut.flat(rng.randf_range(-30, 30), top + 13.0, 0.0), Vector3(26, 10, 17), turned, PALE)
	_box(out, cut.flat(0.0, top - 6.0, 17.0), Vector3(60, 1.6, 0.9), turned, LAMP, 1.0).soft()
	_box(out, cut.flat(0.0, top - 6.0, -17.0), Vector3(60, 1.6, 0.9), turned, LAMP, 1.0).soft()


## A house on tracks beside the way, with a long arm that lowers a bucket wheel into it.
static func _excavator(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var way := _side(rng)
	var room := site.room if site.room > 0.0 else 110.0
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var at := cut.foot(side * (room + 2.0), 0.0, -way * 60.0)
	for x: float in [-17.0, 17.0]:
		var base := at + cut.across * x
		base.y = maxf(site.ground(base), at.y) + 5.0
		_box(out, base, Vector3(8, 10, 38), turned, DARK)
	_box(out, at + Vector3(0, 22, 0), Vector3(25, 7, 27), turned, STEEL)
	_box(out, at + Vector3(0, 44, 0), Vector3(21, 16, 30), turned, YELLOW)
	_box(out, at + Vector3(0, 48, 0) - cut.across * side * 21.6, Vector3(0.8, 4, 24), turned, LAMP, 1.0).soft()
	var mast := at + Vector3(0, 112, 0)
	for z: float in [-12.0, 12.0]:
		_beam(out, at + Vector3(0, 58, 0) + cut.along * z, mast, 3.4, ORANGE)
	_light(out, mast + Vector3(0, 6, 0), 4.0, RED)
	# The arm goes up and down, and the wheel at its end turns
	var reach := (cut.along * way * 0.93 - cut.across * side * 0.36).normalized()
	var beside := reach.cross(Vector3.UP).normalized()
	var root_ := at + Vector3(0, 60, 0) + reach * 22.0
	var arm := Solid.Motion.new()
	arm.hub = root_
	arm.axle = beside
	arm.swing = 0.24
	arm.pace = 0.6
	arm.phase = rng.randf() * TAU
	var end := root_ + reach * 118.0 + Vector3(0, 14, 0)
	for z: float in [-7.0, 7.0]:
		_beam(out, root_ + beside * z, end + beside * z, 3.6, YELLOW, arm)
		_beam(out, root_ + beside * z + Vector3(0, 20, 0), end + beside * z, 2.4, STEEL, arm)
	for n in 5:
		var p := root_.lerp(end, (n + 0.5) / 5.0)
		_beam(out, p - beside * 7.0, p + beside * 7.0 + Vector3(0, 6, 0), 1.8, STEEL, arm)
	var wheel := Solid.Motion.new()
	wheel.rides = arm
	wheel.hub = end
	wheel.axle = beside
	wheel.spin = 1.1
	const BIG := 34.0
	_drum(out, end - beside * 6.0, end + beside * 6.0, 9.0, 9.0, DARK, wheel)
	for n in 10:
		var a := TAU * n / 10.0
		var out_ := reach * cos(a) + Vector3.UP * sin(a)
		var next := reach * cos(a + TAU / 10.0) + Vector3.UP * sin(a + TAU / 10.0)
		_beam(out, end + out_ * BIG, end + next * BIG, 4.6, ORANGE if n % 2 else YELLOW, wheel)
		if n % 2:
			_beam(out, end, end + out_ * BIG, 2.6, STEEL, wheel)
		var round_ := next.slide(out_).normalized()
		_box(out, end + out_ * (BIG + 5.0), Vector3(6.5, 6, 9), Basis(round_, out_, round_.cross(out_)), STEEL, 0.0, wheel)
	# A counterweight and the belt that carries the ore off
	_box(out, at + Vector3(0, 58, 0) - reach * 62.0, Vector3(14, 11, 14), turned, STEEL)
	_beam(out, at + Vector3(0, 58, 0), at + Vector3(0, 58, 0) - reach * 60.0, 5.0, YELLOW)
	_beam(out, mast, at + Vector3(0, 66, 0) - reach * 60.0, 1.8, DARK)


## Four rams in the walls, left and right by turns, that push halfway across.
static func _rams(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	for n in 4:
		var cut := RockFeatures.Cut.new(site, (n - 1.5) * 116.0)
		var turned := _turned(cut.across)
		var low := cut.foot(side * site.room * 0.5).y + rng.randf_range(48, 74)
		var push := Solid.Motion.new()
		push.drift = cut.across * 25.0
		push.pace = rng.randf_range(1.1, 1.4)
		push.phase = n * 1.3 + rng.randf()
		var face := side * 38.0 # from 13 m to 63 m off the middle
		_box(out, cut.flat(face + side * 9.0, low), Vector3(9, 36, 25), turned, YELLOW, 0.0, push)
		_box(out, cut.flat(face - side * 1.0, low), Vector3(1.6, 31, 21), turned, DARK, 0.0, push)
		for k in 3: # stripes that can be seen coming
			_box(out, cut.flat(face + side * 9.0, low - 24.0 + k * 24.0), Vector3(9.5, 4, 25.6), turned, DARK, 0.0, push).soft()
		var wall := cut.edge(side, low) + side * 14.0
		for z: float in [-13.0, 13.0]:
			_drum(out, cut.flat(face + side * 18.0, low, z), cut.flat(wall + side * 30.0, low, z), 6.5, 6.5, PALE, push, 8)
			_drum(out, cut.flat(side * 88.0, low, z), cut.flat(wall + side * 6.0, low, z), 10.5, 11.5, STEEL, null, 8)
		_box(out, cut.flat(wall, low), Vector3(16, 34, 34), turned, STEEL)
		for y: float in [-1.0, 1.0]:
			_light(out, cut.flat(wall - side * 17.0, low + y * 28.0, 26.0), 3.4, RED)
			_light(out, cut.flat(wall - side * 17.0, low + y * 28.0, -26.0), 3.4, RED)
		side = -side


# Moving ore ------------------------------------------------------------------------------------------

## A long train on a high bridge, out of one wall and into the other, over and over.
static func _ore_train(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var high := cut.foot(0.0).y + rng.randf_range(100, 124)
	var left := _wall(cut, -1.0, high)
	var right := _wall(cut, 1.0, high)
	var middle := (left + right) * 0.5
	var half := (right - left) * 0.5 + 16.0
	_box(out, cut.flat(middle, high), Vector3(half, 4, 13), turned, STEEL)
	for z: float in [-13.0, 13.0]:
		_box(out, cut.flat(middle, high + 5.0, z), Vector3(half, 2, 1.2), turned, YELLOW)
		_beam(out, cut.flat(left, high - 24.0, z), cut.flat(right, high - 24.0, z), 2.6, YELLOW)
		var count := 10
		for n in count:
			var x := lerpf(left, right, float(n) / count)
			var y := lerpf(left, right, (n + 1.0) / count)
			_beam(out, cut.flat(x, high - (24.0 if n % 2 else 2.0), z), cut.flat(y, high - (2.0 if n % 2 else 24.0), z), 1.7, ORANGE)
	for side: float in [-1.0, 1.0]: # portals in the rock, and piers at the foot of the slope
		var wall := left if side < 0.0 else right
		_box(out, cut.flat(wall + side * 4.0, high + 16.0), Vector3(9, 27, 21), turned, STEEL)
		_box(out, cut.flat(wall - side * 5.4, high + 15.0), Vector3(1, 13, 13), turned, Color("14181e")).soft()
		_light(out, cut.flat(wall - side * 7.0, high + 36.0), 3.6, RED)
		var pier := side * maxf(absf(wall) - 34.0, 66.0)
		if site.ground(cut.flat(pier, 0.0)) < high - 30.0:
			for z: float in [-1.0, 1.0]:
				_beam(out, cut.foot(pier, -6.0, z * 24.0), cut.flat(pier, high - 24.0, z * 11.0), 3.6, STEEL)
	var long := 34.0
	var cars := 6
	var ride := Solid.Motion.new()
	ride.course = cut.across * _side(rng) * (half + cars * long * 0.5)
	ride.pace = TAU / rng.randf_range(5.0, 6.5)
	ride.phase = rng.randf() * TAU
	for n in cars:
		var x := middle + (n - (cars - 1) * 0.5) * long
		if n == 0 or n == cars - 1:
			_box(out, cut.flat(x, high + 17.0), Vector3(15.5, 9, 9), turned, ORANGE, 0.0, ride)
			_box(out, cut.flat(x, high + 28.0), Vector3(8, 3, 7), turned, DARK, 0.0, ride)
			_light(out, cut.flat(x + (-16.0 if n == 0 else 16.0), high + 17.0), 4.0, LAMP, ride)
		else:
			_box(out, cut.flat(x, high + 13.0), Vector3(15, 6, 9), turned, PALE if n % 2 else YELLOW, 0.0, ride)
			for k in 2:
				var lump := Solid.ball(cut.flat(x - 7.0 + k * 14.0, high + 19.0), 7.5).painted(ORE, 0.7, 0.75).moving(ride)
				lump.sides = 6
				out.append(lump)


## Belts from the canyon floor up to the walls, one after another, with ore riding on them. Under the
## high end or over the low one.
static func _conveyors(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	for n in 3:
		var cut := RockFeatures.Cut.new(site, (n - 1) * 150.0)
		var high := cut.foot(0.0).y + rng.randf_range(142, 168)
		var from := cut.foot(side * site.room * 0.98, 12.0, -14.0)
		var to := cut.flat(cut.edge(-side, high) - side * 8.0, high, 14.0)
		var line := (to - from).normalized()
		var flat := line.cross(Vector3.UP).normalized()
		var frame := Basis(line, flat.cross(line), flat)
		var middle := (from + to) * 0.5
		var half := from.distance_to(to) * 0.5
		_box(out, middle, Vector3(half, 2.2, 10), frame, DARK)
		for z: float in [-10.5, 10.5]:
			_box(out, middle + flat * z + frame.y * 1.5, Vector3(half, 3.4, 1.4), frame, YELLOW)
			_beam(out, from + flat * z - frame.y * 9.0, to + flat * z - frame.y * 9.0, 1.7, ORANGE)
		const STEP := 24.0
		var belt := _running(line, STEP, 34.0, rng.randf() * TAU)
		for k in floori(half * 2.0 / STEP) - 1:
			var lump := Solid.ball(from + line * STEP * (k + 1.0) + frame.y * 6.0 + flat * (3.0 if k % 2 else -3.0), 5.6 + k % 3).painted(ORE, 0.7, 0.75).moving(belt)
			lump.sides = 6
			out.append(lump)
		var turned := _turned(cut.across)
		_box(out, from + Vector3(0, 5, 0), Vector3(17, 14, 19), turned, STEEL)
		_box(out, from + Vector3(0, 20, 0), Vector3(21, 4, 23), turned, YELLOW)
		_box(out, to + Vector3(0, 6, 0), Vector3(13, 14, 18), turned, STEEL)
		_light(out, to + Vector3(0, 24, 0), 3.4, RED)
		var leg := from.lerp(to, 0.68)
		var foot := Vector3(leg.x, site.ground(leg) - 5.0, leg.z)
		if leg.y - foot.y > 25.0 and absf((leg - cut.middle).dot(cut.across)) > 48.0:
			for z: float in [-1.0, 1.0]:
				_beam(out, foot + flat * z * 20.0, leg + flat * z * 8.0 - Vector3(0, 8, 0), 2.8, STEEL)
		side = -side


## Trucks as large as houses on their way through the canyon.
static func _haulers(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var way := _side(rng)
	for n in 4:
		var cut := RockFeatures.Cut.new(site, (n - 1.5) * 104.0)
		var turned := _turned(cut.across)
		var at := cut.foot(side * site.room * rng.randf_range(0.48, 0.6), 0.0)
		at.y = maxf(at.y, minf(site.ground(at + cut.across * 16.0), at.y + 12.0))
		var drive := Solid.Motion.new()
		drive.drift = cut.along * 17.0
		drive.pace = 0.35
		drive.phase = n * 1.1
		drive.lively = true
		var forward := cut.along * way
		for x: float in [-15.0, 15.0]:
			for z: float in [-17.0, 15.0]:
				var hub := at + cut.across * x + forward * z + Vector3(0, 10, 0)
				_drum(out, hub - cut.across * 5.0, hub + cut.across * 5.0, 11.0, 11.0, DARK, drive, 9)
				_drum(out, hub - cut.across * 5.6, hub + cut.across * 5.6, 5.0, 5.0, PALE, drive, 7).soft()
		_box(out, at + Vector3(0, 18, 0), Vector3(12, 5, 32), turned, STEEL, 0.0, drive)
		_box(out, at + Vector3(0, 34, 0) - forward * 8.0, Vector3(20, 11, 25), turned, YELLOW, 0.0, drive)
		_box(out, at + Vector3(0, 32, 0) + forward * 26.0, Vector3(17, 9, 8), turned, ORANGE, 0.0, drive)
		_box(out, at + Vector3(0, 35, 0) + forward * 34.4, Vector3(14, 3.6, 0.8), turned, Color("2c4a66"), 0.0, drive).soft()
		for k in 3:
			var heap := Solid.ball(at + Vector3(0, 46, 0) + forward * (-24.0 + k * 15.0), 12.5).painted(ORE, 0.8, 0.7).moving(drive)
			out.append(heap)
		for x: float in [-12.0, 12.0]:
			_light(out, at + Vector3(0, 20, 0) + forward * 34.0 + cut.across * x, 3.6, LAMP, drive)
			_light(out, at + Vector3(0, 26, 0) - forward * 34.0 + cut.across * x, 2.8, RED, drive)
		side = -side


## A bridge crane with two buckets that swing across the way.
static func _gantry(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var high := cut.foot(0.0).y + 176.0
	var left := cut.edge(-1.0, high * 0.75)
	var right := cut.edge(1.0, high * 0.75)
	var first := rng.randf() * TAU
	for n in 2:
		var z := (n * 2 - 1) * 62.0
		for off: float in [-7.0, 7.0]:
			_beam(out, cut.flat(left, high, z + off), cut.flat(right, high, z + off), 4.0, YELLOW)
		for x: float in [left, right]:
			_beam(out, cut.foot(x, -6.0, z - 18.0), cut.flat(x, high, z), 4.0, STEEL)
			_beam(out, cut.foot(x, -6.0, z + 18.0), cut.flat(x, high, z), 4.0, STEEL)
			_light(out, cut.flat(x, high + 9.0, z), 3.6, RED)
		var hang := cut.flat((n * 2 - 1) * 14.0, high, z)
		_box(out, hang + Vector3(0, 5, 0), Vector3(12, 6, 11), turned, ORANGE)
		var swing := Solid.Motion.new()
		swing.hub = hang
		swing.axle = cut.along
		swing.swing = 0.62
		swing.pace = 1.15
		swing.phase = first + n * PI
		var long := 92.0
		for x: float in [-6.0, 6.0]:
			_beam(out, hang + cut.across * x, hang + cut.across * x * 1.6 - Vector3(0, long, 0), 1.6, DARK, swing)
		_box(out, hang - Vector3(0, long + 8.0, 0), Vector3(14, 10, 13), turned, YELLOW, 0.0, swing)
		_box(out, hang - Vector3(0, long + 3.0, 0), Vector3(14.6, 2.4, 13.6), turned, DARK, 0.0, swing).soft()
		out.append(Solid.ball(hang - Vector3(0, long - 4.0, 0), 11.0).painted(ORE, 0.8, 0.75).moving(swing))


## A furnace against one wall. Molten metal runs along two channels and falls into the river.
static func _smelter(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var wall := cut.edge(side, 60.0)
	var at := cut.foot(wall + side * 6.0, -8.0)
	_drum(out, at, at + Vector3(0, 74, 0), 32.0, 27.0, STEEL, null, 12)
	_drum(out, at + Vector3(0, 74, 0), at + Vector3(0, 112, 0), 27.0, 15.0, ORANGE, null, 12)
	_drum(out, at + Vector3(0, 40, 0), at + Vector3(0, 46, 0), 33.0, 32.6, MOLTEN, null, 12).glow = 1.0
	_drum(out, at + Vector3(0, 112, 0), at + Vector3(0, 116, 0), 13.0, 13.0, MOLTEN, null, 10).glow = 1.0
	for n in 3:
		var stack := at + cut.along * (n - 1) * 27.0 + cut.across * side * 26.0 + Vector3(0, 20, 0)
		_drum(out, stack, stack + Vector3(0, 150 - n * 18, 0), 7.0, 5.0, PALE if n % 2 else STEEL, null, 8)
		_light(out, stack + Vector3(0, 155 - n * 18, 0), 3.2, RED)
	for n in 2:
		var s := side if n == 0 else -side
		var far := RockFeatures.Cut.new(site, n * 130.0)
		var frame := _turned(far.across)
		var low := far.foot(s * 45.0).y
		var high := low + rng.randf_range(104, 122)
		var from := far.edge(s, high) + s * 8.0
		var lip := s * rng.randf_range(30, 38)
		var half := absf(from - lip) * 0.5
		_box(out, far.flat((from + lip) * 0.5, high), Vector3(half, 4, 15), frame, DARK)
		for z: float in [-15.0, 15.0]:
			_box(out, far.flat((from + lip) * 0.5, high + 5.0, z), Vector3(half, 4, 2), frame, STEEL)
		_box(out, far.flat((from + lip) * 0.5, high + 5.0), Vector3(half, 1.6, 12.5), frame, MOLTEN, 1.0).soft()
		_beam(out, far.flat(from, high - 44.0), far.flat(lip + s * 12.0, high - 4.0), 4.2, YELLOW)
		var falls := Solid.block(far.flat(lip - s * 1.0, (low + high) * 0.5 + 2.0), Vector3(12.5, (high - low) * 0.5 + 4.0, 1.2), Basis(far.along, Vector3.UP, far.along.cross(Vector3.UP))).painted(MOLTEN, 0.0, 1.0)
		falls.falls = true
		out.append(falls)
		for k in 6:
			var splash := far.foot(lip + rng.randf_range(-8, 8), 2.0, rng.randf_range(-14, 14))
			out.append(Solid.ball(splash, rng.randf_range(5, 9)).painted(MOLTEN.lightened(0.15 * (k % 3)), 0.5, 1.0).soft())


## Round stores in two rows, tied together by pipes.
static func _silos(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	for n in 6:
		var side := 1.0 if n % 2 else -1.0
		var foot := site.spot(side * 72.0, (n / 2 - 1) * 84.0, -8.0)
		var tall := rng.randf_range(80, 130)
		var color: Color = [PALE, YELLOW, STEEL][rng.randi() % 3]
		_drum(out, foot, foot + Vector3(0, tall, 0), 23.0, 23.0, color, null, 12)
		_drum(out, foot + Vector3(0, tall, 0), foot + Vector3(0, tall + 13, 0), 23.0, 7.0, STEEL, null, 12)
		_drum(out, foot + Vector3(0, tall * 0.6, 0), foot + Vector3(0, tall * 0.6 + 6, 0), 23.7, 23.7, ORANGE, null, 12)
		_light(out, foot + Vector3(0, tall + 16, 0), 3.2, RED)
		if side > 0.0:
			var other := site.spot(-72.0, (n / 2 - 1) * 84.0)
			_beam(out, Vector3(foot.x, foot.y + 72.0, foot.z), other + Vector3(0, 64, 0), 4.5, YELLOW)


# Blasting --------------------------------------------------------------------------------------------

## A wall of rock over more than half of the way, with charges in it. As a ship comes near a siren
## starts, and a hole is blown right through the middle of it. The other side is always open.
static func _blast(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var side := _side(rng)
	var cut := RockFeatures.Cut.new(site)
	var turned := _turned(cut.across)
	var hole := cut.flat(side * 34.0, cut.foot(side * 34.0).y + 64.0)
	var alarm := Solid.alarm(hash([site.land.dice, site.at.snapped(Vector3.ONE), "blast"]), "blast", hole, 0.0)
	var end := absf(cut.edge(side, 120.0)) + 14.0
	var x := -8.0
	while x < end:
		var foot := cut.foot(side * x, -10.0, rng.randf_range(-5, 5))
		var top := hole.y + 62.0 + rng.randf_range(-10, 16)
		var inside := absf(x - 34.0) < BREACH
		if not inside:
			RockFeatures._column(out, foot, top, rng.randf_range(16, 20), rng)
		else: # what is blown out: a sill stays below, a lintel above
			var sill := maxf(hole.y - 42.0, foot.y + 8.0)
			if sill > foot.y + 14.0:
				out.append(Solid.bar(foot, Vector3(foot.x, sill - 8.0, foot.z), 19.0, 15.0))
			for n in 3:
				var fly := Solid.Motion.new()
				fly.alarm = alarm
				fly.delay = BLOW_AFTER
				fly.attack = 0.4
				fly.hold = 6.0
				fly.release = 0.1
				fly.drift = Vector3(0, -230, 0) + cut.across * (x - 34.0) * side * 1.2 # below the ground at once: the pieces that fly are others
				out.append(Solid.ball(Vector3(foot.x, hole.y - 27.0 + n * 27.0, foot.z), 20.0).painted(Color(site.land.shape.rock[n]).lightened(0.1), 0.3).moving(fly))
		x += 21.0
	out.append(Solid.bar(hole + cut.across * side * (BREACH + 18.0) + Vector3(0, 60, 0), hole - cut.across * side * (BREACH + 10.0) + Vector3(0, 58, 0), 18.0, 17.0))
	for n in 14: # hidden in the wall until then
		var a := TAU * n / 14.0
		var fly := Solid.Motion.new()
		fly.alarm = alarm
		fly.delay = BLOW_AFTER
		fly.attack = 1.7
		fly.hold = 0.0
		fly.release = 2.6
		var away := cut.across * cos(a) * rng.randf_range(35, 80) + Vector3.UP * (sin(a) * rng.randf_range(30, 70) + 25.0)
		fly.drift = away + cut.along * (1.0 if n % 2 else -1.0) * rng.randf_range(40, 150)
		var chunk := Solid.ball(hole + away.normalized() * 27.0, rng.randf_range(4, 9)).soft().moving(fly)
		if n % 3 == 0:
			chunk.painted(Color("ffa040"), 0.8, 0.9)
		else:
			chunk.painted(Color("86b5a0"), 0.3)
		out.append(chunk)
	# Charges, stripes and flashing lights say what is coming
	for z: float in [-1.0, 1.0]:
		for n in 6:
			var a := TAU * n / 6.0 + 0.5
			var p := hole + cut.across * cos(a) * (BREACH + 2.0) + Vector3.UP * sin(a) * 38.0 + cut.along * z * 20.0
			_box(out, p, Vector3(4.5, 4.5, 4.5), turned, RED).soft()
			var flash := Solid.Motion.new()
			flash.hub = p + cut.along * z * 6.0
			flash.beat = 0.7
			flash.share = 0.45
			flash.phase = (n % 2) * 0.5
			flash.charge = true
			_light(out, flash.hub, 5.0, Color("ff5a3c"), flash)
	for s: float in [-1.0, 1.0]:
		var post := cut.foot(s * site.room * 0.94, -4.0, 0.0)
		_beam(out, post, post + Vector3(0, 46, 0), 2.6, YELLOW)
		_box(out, post + Vector3(0, 50, 0), Vector3(9, 6, 9), turned, ORANGE, 0.5)


# What was there before ---------------------------------------------------------------------------------

## Clusters of glowing crystals growing out of both walls.
static func _geode(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	out.append_array(Landmarks._crystals(site, rng))
	var color := GEMS[rng.randi() % 3]
	for n in out.size():
		if n % 12 == 0:
			color = GEMS[(n / 12 + rng.randi() % 2) % 3]
		out[n].painted(color.lightened(0.3 if n % 2 else 0.05), 0.0, 0.5)


## A pit with teeth, somewhere from the left to the right of the way, and arms around it that feel
## for whatever flies past. Perils has the rules.
static func _maw(out: Array[Solid], site: Features.Site, rng: RandomNumberGenerator) -> void:
	var cut := RockFeatures.Cut.new(site)
	var mouth := cut.foot(rng.randf_range(-0.72, 0.72) * site.room, 9.0)
	var alarm := Solid.alarm(hash([site.land.dice, site.at.snapped(Vector3.ONE), "maw"]), "maw", mouth, 0.0)
	const ROUND := 36.0
	for n in 12: # lips
		var a := TAU * n / 12.0
		var b := TAU * (n + 1) / 12.0
		var p := mouth + (cut.across * cos(a) + cut.along * sin(a)) * ROUND
		var q := mouth + (cut.across * cos(b) + cut.along * sin(b)) * ROUND
		p.y = maxf(site.ground(p), mouth.y - 9.0) + 3.0
		q.y = maxf(site.ground(q), mouth.y - 9.0) + 3.0
		out.append(Solid.bar(p, q, 11.0, 11.0).painted(FLESH if n % 2 else SKIN, 0.5, 0.16))
	var throat := Solid.drum(mouth - Vector3(0, 12, 0), mouth + Vector3(0, 2, 0), 34.0, 34.0).painted(Color("240a18")).soft()
	throat.sides = 14
	out.append(throat)
	var gullet := Solid.drum(mouth, mouth + Vector3(0, 3.0, 0), 15.0, 15.0).painted(Color("ff3a5a"), 0.0, 0.6).soft()
	gullet.sides = 12
	out.append(gullet)
	var snap := Solid.Motion.new() # teeth close over what comes in
	for ring in 2:
		var count := 14 if ring == 0 else 9
		for n in count:
			var a := TAU * (n + ring * 0.5) / count
			var way := cut.across * cos(a) + cut.along * sin(a)
			var base := mouth + way * (32.0 - ring * 11.0) + Vector3(0, 3.0 - ring * 2.0, 0)
			var chew := Solid.Motion.new()
			chew.hub = base
			chew.axle = way.cross(Vector3.UP).normalized()
			chew.swing = 0.28
			chew.pace = 2.2
			chew.phase = n * 0.9 + ring
			chew.lively = true
			var tooth := Solid.bar(base, base - way * (13.0 - ring * 4.0) + Vector3(0, 15.0 - ring * 4.0, 0), 3.4 - ring * 0.8, 0.3).painted(TOOTH, 0.1).soft()
			tooth.sides = 5
			out.append(tooth.moving(chew if n % 3 == 0 else null))
	for n in 8: # arms, each of four joints that follow one another
		var a := TAU * (n + rng.randf_range(-0.2, 0.2)) / 8.0
		var way := cut.across * cos(a) + cut.along * sin(a)
		var p := mouth + way * 43.0
		p.y = site.ground(p) - 3.0
		var axle := way.cross(Vector3.UP).normalized().rotated(Vector3.UP, rng.randf_range(-0.7, 0.7))
		var lean := rng.randf_range(0.2, 0.38)
		var long := rng.randf_range(25, 31) * (1.0 if n % 2 else 0.8)
		var rise := clampf((p.y - mouth.y) / 90.0, 0.0, 0.65) # those that grow out of the canyon's wall are short, to reach no further
		long *= 1.0 - rise
		lean *= 1.0 - rise * 1.5
		var phase := rng.randf() * TAU
		var pace := rng.randf_range(0.9, 1.4)
		var thick := 7.6
		var on: Solid.Motion = null
		for k in 4:
			var bend := Solid.Motion.new()
			bend.hub = p
			bend.axle = axle
			bend.swing = 0.09 + k * 0.03
			bend.pace = pace
			bend.phase = phase - k * 0.85
			bend.rides = on
			bend.lively = true
			var up := (Vector3.UP * cos(lean) + way * sin(lean)).normalized()
			var next := p + up * long
			var joint := Solid.bar(p, next, thick, thick * 0.68).painted(FLESH if k % 2 else SKIN, 0.3, 0.16).moving(bend)
			joint.sides = 7
			out.append(joint)
			if k < 3:
				_light(out, p.lerp(next, 0.6) - way * thick * 0.75, thick * 0.34, Color("ffb0c8"), bend)
			else:
				_light(out, next, 3.0, Color("ff5a9a"), bend)
			thick *= 0.68
			long *= 0.88
			lean += rng.randf_range(-0.62, -0.18) # they curl back in over the mouth
			p = next
			on = bend
	snap.alarm = alarm
	snap.drift = Vector3(0, 4, 0)
	snap.lively = true
	out.append(Solid.ball(mouth - Vector3(0, 8, 0), 6.0).painted(FLESH, 0.4).soft().moving(snap)) # its tongue stirs, and carries the alarm


# Under the ground ----------------------------------------------------------------------------------------

## A piece of a tunnel over one place on the way: rock from the ceiling up to the plain, crystals and
## lights. `from` is the foot that all pieces of a chunk are measured from.
static func tunnel(out: Array[Solid], land: Mine, p: Vector2, across: Vector3, from: Vector3, rng: RandomNumberGenerator) -> void:
	var at := Vector3(p.x, land.height(p.x, p.y), p.y) - from
	var along := across.cross(Vector3.UP)
	var room := land.floor_at(p.x, p.y)
	var half := room + land.wall_at(p.x, p.y) * 1.35
	var rim := 0.0
	for side: float in [-1.0, 1.0]:
		rim += land.height(p.x + across.x * side * half, p.y + across.z * side * half) * 0.5 - from.y * 0.5
	var high := at.y + rng.randf_range(138, 156)
	rim = maxf(rim, high + 34.0)
	var turned := Basis(across, Vector3.UP, along)
	var slab := Solid.block(Vector3(at.x, (rim + high) * 0.5 + 6.0, at.z), Vector3(half, (rim - high) * 0.5, 38), turned)
	slab.shade = 1.0
	out.append(slab)
	var rib := Solid.bar(Vector3(at.x, high + 10.0, at.z) - across * half, Vector3(at.x, high + 10.0, at.z) + across * half, rng.randf_range(20, 27), rng.randf_range(20, 27))
	rib.shade = 0.92
	out.append(rib)
	var grown := rng.randi() % 2
	for side: float in [-1.0, 1.0]:
		var corner := at + across * side * (room + 18.0)
		corner.y = high - 20.0
		var beam := Solid.bar(corner - along * 30.0, corner + along * 30.0, rng.randf_range(22, 28), rng.randf_range(22, 28))
		beam.shade = 0.92
		out.append(beam)
		var gem := GEMS[rng.randi() % 3]
		var below := rng.randf() < 0.6
		var root_ := at + across * side * (room * rng.randf_range(0.84, 1.0)) + along * rng.randf_range(-12, 12)
		root_.y = land.height(from.x + root_.x, from.z + root_.z) - from.y - 5.0 if below else high - 6.0
		var big := int(side > 0.0) == grown # a large one on one side, small ones on the other
		for k in 4:
			var way := (Vector3.UP * (1.0 if below else -1.0) - across * side * rng.randf_range(0.1, 0.75) + along * rng.randf_range(-0.6, 0.6)).normalized()
			var long := (rng.randf_range(42, 62) if big else rng.randf_range(18, 32)) * (1.0 if k == 0 else 0.55)
			var thick := long * 0.12 + 1.0
			var foot := root_ + along * (k - 1.5) * 6.0
			var stem := Solid.bar(foot, foot + way * long * 0.75, thick * 0.8, thick).painted(gem, 0.0, 0.6)
			stem.sides = 5
			var point := Solid.bar(foot + way * long * 0.75, foot + way * long, thick, 0.3).painted(gem.lightened(0.4), 0.0, 0.75)
			point.sides = 5
			out.append_array([stem, point] as Array[Solid])
	if rng.randf() < 0.7: # work lights along the ceiling
		_box(out, Vector3(at.x, high - 14.0, at.z), Vector3(room * 0.3, 1.6, 2.2), turned, LAMP, 1.0).soft()
