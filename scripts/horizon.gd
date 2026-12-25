class_name Horizon
extends RefCounted
## The map EVENT HORIZON: two black holes, and in the middle, where their pulls cancel
## out, the station they are taking apart. Its pieces and many rocks spiral slowly
## inwards. Everything is the same after half a turn around the upright axis, so
## neither side has the better start.

const APART := 600.0 ## from the middle to each hole
const SIZE := 110.0
const PULL := 2.0e6 ## 5 m/s^2 in the middle of the map, 22 at 300 m, 50 at 200 m
const TILT := Vector3(0.30, 1.0, 0.22)
const EMBER := Color(1.0, 0.50, 0.16)
const FROST := Color(0.30, 0.62, 1.0)

const START := 880.0 ## metres from the hole where the debris appears
const PERIOD := 240.0 ## seconds until it is swallowed
const TURN := 24.0 ## how far round it would go, in radians
const SCRAPS := 18 ## for each hole; the rest of CHOSEN are rocks
## Numbers that stand for ways down on which nothing drifts through the station, a gate
## or each other. tools/find_debris.gd finds them; run it again after changing anything above.
const CHOSEN: Array[int] = [
	2, 1112, 2023, 3032, 4049, 5087, 6040, 7194, 8014, 9054, 10075, 11221, 12099, 13237, 14108,
	15020, 16063, 17059, 18037, 19001, 20063, 21038, 22003, 23004, 24008, 25031, 26040, 27034, 28008, 29002,
	30011, 31005, 32021, 33003, 34045, 35007, 36002, 37031, 38001, 39006, 40009, 41024, 42003, 43048, 44091,
	45009, 46011, 47037, 48018, 49043, 50002, 51038, 52031, 53089, 54019, 55011, 56047, 57036,
]
const BELT := 24 ## pairs of rocks that circle the whole place


## Something that spirals into a black hole, and starts again far out.
class Fall extends MapMover:
	var hole: Vector3
	var east: Vector3 ## the plane it falls in
	var north: Vector3
	var start := 0.0 ## how far along it is at time 0, as part of the way
	var angle := 0.0
	var spin_axis := Vector3.UP
	var spin := 0.0 ## radians per second
	var kind := 0 ## which mesh shows it: rocks 0 to 4, then the scraps
	var size := 1.0 ## of that mesh
	var facing := Basis.IDENTITY ## and which way it is turned

	func pose(time: float) -> Transform3D:
		var age := fposmod(start + time / PERIOD, 1.0)
		var left := sqrt(1.0 - age)
		var far := START * left
		var turn := angle + TURN * (1.0 - sqrt(left))
		var grown := minf(smoothstep(0.0, 0.02, age), smoothstep(SIZE * 0.9, SIZE * 1.05, far))
		var at := hole + (east * cos(turn) + north * sin(turn)) * far
		return Transform3D(Basis(spin_axis, fposmod(spin * time, TAU)).scaled(Vector3.ONE * grown), at)

	func leg(time: float) -> int:
		return floori(start + time / PERIOD)

	## The same, drawn out into a thread close to the hole.
	func shown(time: float) -> Transform3D:
		var at := pose(time)
		at.basis = at.basis * facing.scaled(Vector3.ONE * size)
		var out := at.origin - hole
		var far := out.length()
		var close := clampf(1.0 - (far / SIZE - 1.0) / 1.1, 0.0, 1.0)
		if close > 0.0:
			out /= far
			var long := 1.0 + close * close * 3.0
			var thin := 1.0 / sqrt(long)
			var stretch := Basis(
				Vector3.RIGHT * thin + out * out.x * (long - thin),
				Vector3.UP * thin + out * out.y * (long - thin),
				Vector3.BACK * thin + out * out.z * (long - thin))
			at.basis = stretch * at.basis
		return at


static func half_turn(p: Vector3) -> Vector3:
	return Vector3(-p.x, p.y, -p.z)


static func build(a: Arena) -> void:
	Maps.face_off(a, Vector3(0, 0, 1050), Vector3(0, 0, -1050))
	a.add_well(Vector3(APART, 0, 0), SIZE, PULL, TILT, EMBER)
	a.add_well(Vector3(-APART, 0, 0), SIZE, PULL, half_turn(TILT), FROST)
	# A figure of eight around both holes, and through the station's ring
	a.add_gates([
		Vector3(0, 0, 1050), Vector3(430, 60, 640), Vector3(900, 50, 260), Vector3(890, -50, -270), Vector3(420, -60, -480),
		Vector3(0, 0, -260), Vector3(0, 0, 0), Vector3(-150, 20, 330), Vector3(-560, 60, 480), Vector3(-920, 40, 200),
		Vector3(-900, -40, -290), Vector3(-430, 160, -560), Vector3(-30, 260, -150), Vector3(20, 200, 500),
	], {5: Vector3.BACK, 6: Vector3.BACK})
	_station(a)
	_debris(a)
	_belt(a)


## Half a ring of rooms around a hub that is gone, and two arms the holes are pulling off.
static func _station(a: Arena) -> void:
	const RING := 98.0
	for i in 14:
		if i in [2, 5, 9, 12]: # already on their way down
			continue
		var turned := Basis(Vector3.BACK, TAU * i / 14)
		var out := turned * Vector3.RIGHT
		a.add_block(out * RING, turned, Vector3(20, 42, 46), 0)
		a.add_block(out * (RING - 11.5), turned, Vector3(3, 30, 8), 2)
		a.add_block(out * (RING + 13), turned, Vector3(6, 22, 64), 1)
	for side: float in [-1.0, 1.0]:
		var at := func(x: float, y: float, z: float) -> Vector3: return Vector3(side * x, y, side * z)
		a.add_block(at.call(152, 0, 0), Basis.IDENTITY, Vector3(76, 16, 16), 1)
		a.add_block(at.call(212, 3, 2), Basis(Vector3.UP, 0.10), Vector3(48, 26, 26), 0)
		a.add_block(at.call(212, 17.5, 2), Basis(Vector3.UP, 0.10), Vector3(30, 3, 6), 2)
		a.add_block(at.call(254, 9, 7), Basis(Vector3.UP, 0.22) * Basis(Vector3.BACK, side * 0.12), Vector3(30, 12, 12), 1)
		for wing: float in [-1.0, 1.0]: # solar panels
			a.add_block(at.call(160, wing * 46, 0), Basis(Vector3.RIGHT, 0.35), Vector3(34, 74, 3), 0)
			a.add_block(at.call(160, wing * 10, 0), Basis.IDENTITY, Vector3(5, 12, 5), 1)
	a.add_beacon(Vector3(0, RING + 24, 0), Color(1.0, 0.25, 0.15), 16.0, 0.6)
	a.add_beacon(Vector3(0, -RING - 24, 0), Color(1.0, 0.25, 0.15), 16.0, 0.6)


## Pairs, one falling into each hole.
static func _debris(a: Arena) -> void:
	for n in CHOSEN.size():
		var fall := make_fall(a, n, CHOSEN[n])
		a.movers.append(fall)
		a.movers.append(_twin(a, fall))
	for fall: Fall in a.movers:
		fall.top_speed = 90.0
		fall.drawn = false


static func make_fall(a: Arena, n: int, dice: int) -> Fall:
	var rng := RandomNumberGenerator.new()
	rng.seed = dice
	var fall := Fall.new()
	fall.hole = a.wells[0].position
	fall.start = rng.randf()
	fall.angle = rng.randf() * TAU
	var axis := (a.wells[0].axis + Vector3(rng.randfn(), rng.randfn(), rng.randfn()) * 0.16).normalized()
	fall.east = axis.cross(Vector3.BACK).normalized()
	fall.north = axis.cross(fall.east)
	fall.spin_axis = Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
	if n < SCRAPS:
		fall.kind = 5 + n % 4
		fall.spin = rng.randf_range(0.10, 0.30)
		_scrap(fall, n % 4)
	else:
		fall.kind = n % 5
		fall.spin = rng.randf_range(0.03, 0.14)
		fall.size = lerpf(8.0, 46.0, pow(rng.randf(), 1.8))
		fall.add_rock(Vector3.ZERO, fall.size, fall.kind)
	return fall.measure() as Fall


## The same for the other hole.
static func _twin(a: Arena, one: Fall) -> Fall:
	var other := Fall.new()
	other.hole = a.wells[1].position
	other.start = one.start
	other.angle = one.angle
	other.east = half_turn(one.east)
	other.north = half_turn(one.north)
	other.spin_axis = half_turn(one.spin_axis)
	other.spin = one.spin
	other.kind = one.kind
	other.size = one.size
	other.facing = Basis(Vector3.UP, PI)
	other.solids.rocks.assign(one.solids.rocks)
	for block in one.solids.blocks:
		other.add_block(other.facing * block.transform.origin, other.facing * block.transform.basis, block.half * 2.0, block.kind)
	return other.measure() as Fall


## Pieces of the station.
static func _scrap(to: MapMover, kind: int) -> void:
	match kind:
		0: # a wall with its ribs
			to.add_block(Vector3.ZERO, Basis.IDENTITY, Vector3(42, 5, 30), 0)
			for x: float in [-13.0, 13.0]:
				to.add_block(Vector3(x, 4, 0), Basis.IDENTITY, Vector3(4, 4, 36), 1)
			to.add_block(Vector3(0, -3.5, 4), Basis.IDENTITY, Vector3(16, 2, 4), 2)
		1: # a girder
			to.add_block(Vector3.ZERO, Basis.IDENTITY, Vector3(6, 6, 62), 1)
			for z: float in [-22.0, 0.0, 22.0]:
				to.add_block(Vector3(0, 0, z), Basis(Vector3.BACK, 0.78), Vector3(24, 5, 5), 0)
		2: # a fuel tank
			to.add_block(Vector3.ZERO, Basis.IDENTITY, Vector3(18, 18, 36), 0)
			to.add_block(Vector3(0, 0, 20), Basis.IDENTITY, Vector3(12, 12, 6), 1)
			to.add_block(Vector3(0, 0, -20), Basis.IDENTITY, Vector3(12, 12, 6), 1)
			to.add_block(Vector3(9.5, 0, 4), Basis.IDENTITY, Vector3(3, 8, 14), 2)
		3: # two rooms of the ring
			for side: float in [-1.0, 1.0]:
				var turned := Basis(Vector3.BACK, side * 0.22)
				to.add_block(Vector3(-absf(side) * 3, side * 19, 0), turned, Vector3(18, 38, 40), 0)
				to.add_block(Vector3(-13.5, side * 17, 0), turned, Vector3(3, 24, 8), 2)


## Rocks far out, too far to be pulled in for now. They circle all together.
static func _belt(a: Arena) -> void:
	var belt := MapMover.Spin.new()
	belt.at = Transform3D(Basis(Vector3.BACK, 0.16), Vector3.ZERO)
	belt.rate = 0.0075
	belt.top_speed = 4.0
	var rng := RandomNumberGenerator.new()
	rng.seed = 12
	var tries := 0
	while belt.solids.rocks.size() < BELT * 2 and tries < 2000:
		tries += 1
		var radius := lerpf(16.0, 125.0, pow(rng.randf(), 2.2))
		var turn := rng.randf() * TAU
		var at := Vector3(cos(turn), 0, sin(turn)) * rng.randf_range(1560.0, 2250.0) + Vector3(0, rng.randfn() * 190.0, 0)
		if belt.solids.rocks.any(func(r: Arena.Rock) -> bool: return r.position.distance_to(at) < r.radius + radius + 40.0):
			continue
		var turned := Basis.from_euler(Vector3(rng.randf(), rng.randf(), rng.randf()) * TAU)
		belt.add_rock(at, radius, tries % 5, turned)
		belt.add_rock(half_turn(at), radius, tries % 5, turned)
	belt.measure()
	a.movers.append(belt)
