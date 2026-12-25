class_name Carrier
extends RefCounted
## The giant alien carrier of the mission: its hull in five sections, where everything on
## it sits, and how it stands right now. Its own space has the bow at -Z. It only knows how
## it turns and what has broken off; Mission decides what happens. No nodes.

enum { BOW, STERN, PORT, STARBOARD, TOWER }

const PLACE := Vector3(0, 0, -900) ## its middle, which stays there
const BUBBLE := Vector3(470, 290, 760) ## half the size of the shield around it, on each axis
const MUZZLE := Vector3(0, 0, -655)
const BREACH := Vector3(0, 0, -190) ## where the rails begin
const RINGS: Array[Vector3] = [Vector3(-255, 0, -170), Vector3(255, 0, -170), Vector3(-255, 0, 235), Vector3(255, 0, 235)] ## the lift engines, open in the middle
const RING := 92.0 ## metres from the middle of one to its rim
const GENERATORS: Array[Vector3] = [Vector3(0, 74, -120), Vector3(-255, 58, 32), Vector3(255, 58, 32), Vector3(-34, 88, 340), Vector3(0, -96, -110), Vector3(0, -112, 250)]
const FEET: Array[Vector3] = [Vector3(0, 48, -120), Vector3(-255, 28, 32), Vector3(255, 28, 32), Vector3(-34, 44, 340), Vector3(0, -58, -110), Vector3(0, -76, 250)] ## where each of them stands on the hull
const CORES: Array[Vector3] = [Vector3(-255, -40, 32), Vector3(255, -40, 32), Vector3(62, 112, 98), Vector3(0, -82, 80)] ## weak spots
const CORE_ON: Array[int] = [PORT, STARBOARD, TOWER, STERN] ## the section each belongs to
const BAYS: Array[Vector3] = [Vector3(-128, -6, 130), Vector3(128, -6, 130), Vector3(-22, 70, -175), Vector3(22, 70, -175)] ## where fighters come out
const BAY_WAYS: Array[Vector3] = [Vector3(-1, 0, -0.2), Vector3(1, 0, -0.2), Vector3(-0.35, 0.35, -1), Vector3(0.35, 0.35, -1)]

const DARK := Color(0.27, 0.20, 0.38)
const SHELL := Color(0.42, 0.30, 0.56)
const EDGE := Color(0.56, 0.38, 0.66)
const BONE := Color(0.74, 0.68, 0.82)
const GLOW := Color(0.25, 1.0, 0.80)
const HOT := Color(1.0, 0.25, 0.62)


## What the sections know of the whole.
class Helm:
	var yaw := PI ## as it was at `time`
	var pitch := 0.0
	var yaw_rate := 0.0 ## radians per second
	var pitch_rate := 0.0
	var time := 0.0
	var broke := PackedFloat32Array() ## when each section came off, or INF
	var broke_turn := PackedVector2Array() ## and the yaw and pitch it had then
	var burnt := PackedFloat32Array() ## when nothing is left of it

	func turn(at: float) -> Basis:
		return Basis(Vector3.UP, yaw + yaw_rate * (at - time)) * Basis(Vector3.RIGHT, pitch + pitch_rate * (at - time))


## A part of the hull that can come off. Until then it moves with the rest.
class Section extends MapMover:
	const SPEED := 34.0 ## m/s at which it drifts off in the end
	const TUMBLE := 0.16 ## radians per second

	var helm: Helm
	var index := 0
	var push := Vector3.ZERO ## the way it goes, in the carrier's space
	var spin := Vector3.UP

	func pose(at: float) -> Transform3D:
		var since := at - helm.broke[index]
		if since <= 0.0:
			return Transform3D(helm.turn(at), PLACE)
		if at >= helm.burnt[index]:
			return Transform3D(Basis.from_scale(Vector3.ZERO), PLACE)
		var before := helm.broke_turn[index]
		var turn := Basis(Vector3.UP, before.x) * Basis(Vector3.RIGHT, before.y)
		var gone := since * since / (since + 2.5) # it starts slowly
		return Transform3D(turn, PLACE) * Transform3D(Basis.IDENTITY, hub + push * SPEED * gone) * Transform3D(Basis(spin, TUMBLE * gone), Vector3.ZERO) * Transform3D(Basis.IDENTITY, -hub)

	## Anything it was known to be may be wrong now.
	func forget() -> void:
		_settled = Vector2(INF, INF)
		_seen_at = INF


var helm := Helm.new()
var sections: Array[Section] = []


func _init() -> void:
	const PUSH: Array[Vector3] = [Vector3(0.1, 0.25, -1), Vector3(-0.1, -0.2, 1), Vector3(-1, -0.25, 0.1), Vector3(1, 0.3, -0.1), Vector3(0.45, 1, 0.3)]
	const SPIN: Array[Vector3] = [Vector3(1, 0.2, 0.3), Vector3(1, -0.3, -0.2), Vector3(0.3, 0.3, 1), Vector3(0.3, -0.4, -1), Vector3(1, 0.4, -0.8)]
	for i in 5:
		var s := Section.new()
		s.helm = helm
		s.index = i
		s.push = PUSH[i].normalized()
		s.spin = SPIN[i].normalized()
		s.top_speed = 110.0
		s.drawn = false # see CarrierView
		sections.append(s)
	reset()
	_build_bow(sections[BOW])
	_build_stern(sections[STERN])
	for side: float in [-1.0, 1.0]:
		_build_wing(sections[PORT if side < 0.0 else STARBOARD], side)
	_build_tower(sections[TOWER])
	for n in GENERATORS.size(): # what each of them stands on
		var s := sections[_section_of(FEET[n])]
		var up := (GENERATORS[n] - FEET[n]).normalized()
		s.solids.pieces.append(Piece.drum(FEET[n] - up * 14.0, GENERATORS[n] - up * 13.0, 20.0, 9.0, 6).painted(EDGE))
		for k in 3: # claws around it
			var out := Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 3.0 + 0.5)
			s.decor.append(Piece.drum(GENERATORS[n] - up * 16.0 + out * 9.0, GENERATORS[n] + out * 20.0, 3.5, 2.2, 5).painted(BONE))
			s.decor.append(Piece.drum(GENERATORS[n] + out * 20.0, GENERATORS[n] + up * 19.0 + out * 11.0, 2.2, 0.3, 5).painted(BONE))
	for s in sections:
		s.measure()


static func _section_of(at: Vector3) -> int:
	if absf(at.x) > 150.0:
		return PORT if at.x < 0.0 else STARBOARD
	return BOW if at.z < 0.0 else STERN


# How it stands ------------------------------------------------------------------------

## As new, with the bow toward +Z, where the pilots come from.
func reset() -> void:
	helm.yaw = PI
	helm.pitch = 0.0
	helm.yaw_rate = 0.0
	helm.pitch_rate = 0.0
	helm.time = 0.0
	helm.broke.resize(5)
	helm.broke.fill(INF)
	helm.broke_turn.resize(5)
	helm.broke_turn.fill(Vector2.ZERO)
	helm.burnt.resize(5)
	helm.burnt.fill(INF)
	forget()


func forget() -> void:
	for s in sections:
		s.forget()


func pose(at: float) -> Transform3D:
	return Transform3D(helm.turn(at), PLACE)


func is_whole(section: int) -> bool:
	return helm.broke[section] == INF


## Turns with these rates (radians per second) from now on.
func steer(time: float, yaw_rate: float, pitch_rate: float) -> void:
	var gone := time - helm.time
	helm.yaw = wrapf(helm.yaw + helm.yaw_rate * gone, -PI, PI)
	helm.pitch += helm.pitch_rate * gone
	helm.time = time
	helm.yaw_rate = yaw_rate
	helm.pitch_rate = pitch_rate


## A section comes off, and burns out after so many seconds.
func break_off(section: int, time: float, lasts: float) -> void:
	helm.broke[section] = time
	helm.broke_turn[section] = Vector2(helm.yaw + helm.yaw_rate * (time - helm.time), helm.pitch + helm.pitch_rate * (time - helm.time))
	helm.burnt[section] = time + lasts


## Is a place inside the bubble?
func surrounds(at: Vector3, time: float) -> bool:
	return (pose(time).affine_inverse() * at / BUBBLE).length_squared() < 1.0


## How much of the way from `a` to `b` is left before it enters the bubble from outside: 0 to 1,
## or 2 if it does not.
func enters(a: Vector3, b: Vector3, time: float) -> float:
	if Geometry3D.get_closest_point_to_segment(PLACE, a, b).distance_squared_to(PLACE) > BUBBLE.z * BUBBLE.z:
		return 2.0
	var into := pose(time).affine_inverse()
	var from := into * a / BUBBLE
	var way := into * b / BUBBLE - from
	var c := from.length_squared() - 1.0
	var half := from.dot(way)
	var long := way.length_squared()
	if c <= 0.0 or half >= 0.0 or long < 0.0000001:
		return 2.0
	var root := half * half - long * c
	if root < 0.0:
		return 2.0
	var t := (-half - sqrt(root)) / long
	return t if t <= 1.0 else 2.0


# Its hull ------------------------------------------------------------------------------

## Six corners across the hull: half the width, the height above and the depth below.
static func _rib(z: float, wide: float, top: float, low: float, x := 0.0) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x + wide, 2, z), Vector3(x + wide * 0.72, top, z), Vector3(x - wide * 0.72, top, z),
		Vector3(x - wide, 2, z), Vector3(x - wide * 0.55, -low, z), Vector3(x + wide * 0.55, -low, z)])


static func _build_bow(s: Section) -> void:
	var p := s.solids.pieces
	p.append(Piece.between(_rib(0, 98, 46, 62), _rib(-110, 92, 44, 58)).painted(SHELL))
	p.append(Piece.between(_rib(-110, 92, 44, 58), _rib(-215, 78, 38, 46)).painted(DARK))
	p.append(Piece.box(Vector3(0, 49, -95), Basis.IDENTITY, Vector3(118, 9, 190)).painted(BONE.darkened(0.45))) # flight deck
	p.append(Piece.beam(Vector3(0, -62, 0), Vector3(0, -48, -200), 16).painted(EDGE))
	for side: float in [-1.0, 1.0]:
		var at := [Vector3(side * 50, 0, -205), Vector3(side * 82, 0, -330), Vector3(side * 78, -4, -470), Vector3(side * 44, -12, -590)]
		var size := [Vector2(30, 36), Vector2(27, 32), Vector2(19, 24), Vector2(3, 5)]
		for n in 3: # horns that hold the gun between them
			var ends: Array[PackedVector3Array] = []
			for k in [n, n + 1]:
				var w: Vector2 = size[k]
				ends.append(PackedVector3Array([at[k] + Vector3(w.x, 0, 0), at[k] + Vector3(w.x * 0.4, w.y, 0), at[k] + Vector3(-w.x * 0.6, w.y * 0.7, 0),
					at[k] + Vector3(-w.x, 0, 0), at[k] + Vector3(-w.x * 0.5, -w.y, 0), at[k] + Vector3(w.x * 0.5, -w.y * 0.8, 0)]))
			p.append(Piece.between(ends[0], ends[1]).painted([SHELL, DARK, EDGE][n]))
			var a: Vector3 = at[n].lerp(at[n + 1], 0.35) # a thorn on the outside of each
			p.append(Piece.drum(a + Vector3(side * size[n].x * 0.6, size[n].y * 0.4, 0), a + Vector3(side * (size[n].x + 26), size[n].y + 22, 46), 7, 0.4, 5).painted(BONE))
		s.decor.append(Piece.beam(Vector3(side * 81, 3, -215), Vector3(side * 110.5, 3, -330), 3.0).painted(GLOW, true))
		s.decor.append(Piece.beam(Vector3(side * 110.5, 3, -330), Vector3(side * 98, 0, -470), 3.0).painted(GLOW, true))
		# The rails, and the magnets around them
		p.append(Piece.between(_bar(side * 17, -190, 11, 15), _bar(side * 15, -640, 5, 8)).painted(BONE))
		s.decor.append(Piece.beam(Vector3(side * 6.8, 0, -200), Vector3(side * 9.5, 0, -636), 1.6).painted(HOT, true))
		for n in 9:
			s.decor.append(Piece.box(Vector3(side * 95.5 * (1.0 - n * 0.012), 24, -10 - n * 22), Basis(Vector3.BACK, side * -0.35), Vector3(3, 5, 11)).painted(GLOW if n % 3 else HOT, true))
	for n in 7:
		var z := -250.0 - n * 58.0
		var r := 34.0 - n * 2.4
		for k in 4:
			var out := Vector3(cos(TAU * (k + 0.5) / 4), sin(TAU * (k + 0.5) / 4), 0)
			var along := Vector3(-out.y, out.x, 0)
			p.append(Piece.box(Vector3(0, 0, z) + out * r * 0.86, Basis(along, out, along.cross(out)), Vector3(r * 1.5, 7, 13)).painted(SHELL if n % 2 else EDGE))
		s.decor.append(Piece.box(Vector3(0, r + 0.5, z), Basis.IDENTITY, Vector3(5, 3, 8)).painted(HOT, true))
	for x: float in [-42.0, 0.0, 42.0]: # lights along the deck
		for n in 5:
			s.decor.append(Piece.box(Vector3(x, 53.8, -20 - n * 38), Basis.IDENTITY, Vector3(2.2, 1.4, 18)).painted(GLOW, true))
	for side: float in [-1.0, 1.0]: # where fighters come up onto it
		s.decor.append(Piece.box(Vector3(side * 26, 54, -168), Basis.IDENTITY, Vector3(30, 1.4, 34)).painted(HOT.darkened(0.25), true))


static func _bar(x: float, z: float, w: float, h: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x + w, -h, z), Vector3(x + w, h, z), Vector3(x - w, h, z), Vector3(x - w, -h, z)])


static func _build_stern(s: Section) -> void:
	var p := s.solids.pieces
	p.append(Piece.between(_rib(0, 98, 46, 62), _rib(150, 112, 48, 74)).painted(SHELL))
	p.append(Piece.between(_rib(150, 112, 48, 74), _rib(300, 104, 46, 70)).painted(DARK))
	p.append(Piece.between(_rib(300, 104, 46, 70), _rib(440, 66, 34, 40)).painted(SHELL))
	p.append(Piece.box(Vector3(-14, 50, 130), Basis.IDENTITY, Vector3(100, 9, 260)).painted(BONE.darkened(0.45)))
	p.append(Piece.beam(Vector3(0, -64, 0), Vector3(0, -76, 300), 18).painted(EDGE))
	for x: float in [-38.0, 0.0, 38.0]: # main engines
		var y := -4.0 if x else 6.0
		p.append(Piece.drum(Vector3(x, y, 436), Vector3(x, y, 476), 17, 23, 8).painted(EDGE))
		s.decor.append(Piece.drum(Vector3(x, y, 474), Vector3(x, y, 478), 18, 16, 8).painted(HOT, true))
	for side: float in [-1.0, 1.0]:
		for n in 3: # a crest of blades at the back
			var z := 330.0 + n * 38.0
			var high := 118.0 - n * 20.0
			p.append(Piece.plate(PackedVector3Array([Vector3(side * 60, 34, z - 26), Vector3(side * (78 + n * 8), high, z + 52), Vector3(side * (80 + n * 8), high - 8, z + 66), Vector3(side * 58, 30, z + 26)]),
				Vector3(1, side * -0.2, 0).normalized(), 6).painted(EDGE if n else BONE))
		# The hangar, a lit mouth in the flank
		var mouth := Vector3(side * 108, -4, 130)
		s.decor.append(Piece.box(mouth, Basis.IDENTITY, Vector3(9, 30, 92)).painted(HOT.darkened(0.35), true))
		for y: float in [-20.0, 15.0]:
			p.append(Piece.box(Vector3(side * 112, y, 130), Basis.IDENTITY, Vector3(14, 7, 112)).painted(BONE))
		for z: float in [78.0, 182.0]:
			p.append(Piece.box(Vector3(side * 112, -3, z), Basis.IDENTITY, Vector3(14, 36, 8)).painted(BONE))
		for n in 5: # ribs under the belly
			var z := 40.0 + n * 62.0
			p.append(Piece.drum(Vector3(side * 96, -8, z), Vector3(side * 40, -84 + n * 3, z + 14), 10, 5, 5).painted(EDGE))
		for n in 6:
			s.decor.append(Piece.box(Vector3(side * 101, 24, 205 + n * 20), Basis(Vector3.BACK, side * -0.35), Vector3(3, 5, 10)).painted(GLOW if n % 3 else HOT, true))
	for n in 6:
		s.decor.append(Piece.box(Vector3(-14, 54.8, 24 + n * 40), Basis.IDENTITY, Vector3(2.2, 1.4, 20)).painted(GLOW, true))


## Two lift engines and the pontoon between them, on arms.
static func _build_wing(s: Section, side: float) -> void:
	var p := s.solids.pieces
	var x := side * 255.0
	for ring in RINGS:
		if signf(ring.x) != side:
			continue
		for n in 12:
			var out := Vector3(cos(TAU * (n + 0.5) / 12), 0, sin(TAU * (n + 0.5) / 12))
			var along := Vector3(-out.z, 0, out.x)
			p.append(Piece.box(ring + out * (RING - 9), Basis(along, Vector3.UP, along.cross(Vector3.UP)), Vector3(50, 34, 18)).painted(SHELL if n % 2 else DARK))
			s.decor.append(Piece.box(ring + out * (RING - 18.5), Basis(along, Vector3.UP, along.cross(Vector3.UP)), Vector3(41, 5, 2.4)).painted(GLOW, true))
			if n % 3 == 1: # thorns on the rim
				p.append(Piece.drum(ring + out * (RING - 6) + Vector3.UP * 8, ring + out * (RING + 16) + Vector3.UP * 40, 7, 0.4, 5).painted(BONE))
		var z := ring.z
		var inner := side * (74.0 if z < 0.0 else 94.0)
		for y: float in [-9.0, 9.0]: # arms to the hull
			p.append(Piece.between(_bar_across(inner, z * 0.86, 26, 12, y), _bar_across(side * 168, z, 18, 6, y * 0.6)).painted(EDGE if y > 0 else DARK))
	p.append(Piece.between(_rib(-86, 26, 20, 20, x), _rib(32, 44, 28, 32, x)).painted(SHELL))
	p.append(Piece.between(_rib(32, 44, 28, 32, x), _rib(150, 26, 20, 20, x)).painted(DARK))
	p.append(Piece.between(_bar_across(side * 92, 20, 22, 10, 0), _bar_across(side * 220, 32, 30, 8, 0)).painted(EDGE))
	p.append(Piece.drum(Vector3(x + side * 34, 6, 0), Vector3(x + side * 92, 34, 96), 13, 0.4, 5).painted(BONE))
	for n in 7:
		s.decor.append(Piece.box(Vector3(x + side * 38, 13, -10 + n * 15), Basis(Vector3.BACK, side * -0.35), Vector3(2.6, 4, 8)).painted(GLOW, true))


static func _bar_across(x: float, z: float, wide: float, high: float, y: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x, y - high, z - wide), Vector3(x, y + high, z - wide), Vector3(x, y + high, z + wide), Vector3(x, y - high, z + wide)])


static func _build_tower(s: Section) -> void:
	var p := s.solids.pieces
	var x := 66.0
	p.append(Piece.between(_level(x, 40, 30, 58, 150), _level(x, 92, 22, 44, 156)).painted(SHELL))
	p.append(Piece.between(_level(x, 92, 30, 56, 154), _level(x, 104, 32, 60, 152)).painted(EDGE))
	p.append(Piece.between(_level(x, 104, 24, 46, 156), _level(x, 142, 15, 30, 166)).painted(DARK))
	p.append(Piece.between(_level(x, 142, 21, 36, 166), _level(x, 150, 19, 34, 166)).painted(BONE))
	for side: float in [-1.0, 1.0]:
		p.append(Piece.drum(Vector3(x + side * 14, 146, 172), Vector3(x + side * 34, 214, 208), 7, 0.4, 5).painted(BONE))
		for n in 3:
			s.decor.append(Piece.box(Vector3(x + side * (31.6 - n * 0.4), 98, 122 + n * 30), Basis.IDENTITY, Vector3(3, 5, 20)).painted(GLOW, true))
	s.decor.append(Piece.box(Vector3(x, 98, 92.5), Basis.IDENTITY, Vector3(50, 5, 3)).painted(GLOW, true))
	s.decor.append(Piece.box(Vector3(x, 124, 123.5), Basis(Vector3.RIGHT, -0.45), Vector3(26, 9, 3)).painted(HOT, true))


static func _level(x: float, y: float, wide: float, long: float, z: float) -> PackedVector3Array:
	return PackedVector3Array([Vector3(x - wide, y, z - long * 0.8), Vector3(x - wide * 0.6, y, z - long), Vector3(x + wide * 0.6, y, z - long), Vector3(x + wide, y, z - long * 0.8),
		Vector3(x + wide, y, z + long), Vector3(x - wide, y, z + long)])


# The map around it ----------------------------------------------------------------------

const HOME := Vector3(0, -70, 2200) ## the pilots' own, smaller carrier
const LANES: Array[Vector3] = [Vector3(-22, 0, 0), Vector3(22, 0, 0), Vector3(-66, 6, 0), Vector3(66, 6, 0)]


## Where a pilot starts, and comes back to: just out of a launch bay, facing the enemy.
static func launch(slot: int) -> Transform3D:
	return Transform3D(Basis.IDENTITY, HOME + Vector3(0, 4, -152) + LANES[slot % LANES.size()])


static func build_map(a: Arena) -> void:
	a.carrier = Carrier.new()
	for s in a.carrier.sections:
		a.movers.append(s)
	_build_home(a)
	a.spawn = launch(0)
	a.duel_spawns = [launch(0), launch(1)]
	# Dead ships from the fight before this one, to hide behind
	var hulks: Array[Transform3D] = []
	for at: Array in [[Vector3(-330, 40, 1310), 0.5], [Vector3(360, -60, 1150), 2.3], [Vector3(40, 170, 900), 1.2], [Vector3(-620, -90, 720), 4.0], [Vector3(700, 120, 560), 5.2], [Vector3(-190, -150, 430), 3.1], [Vector3(270, 50, 200), 0.1]]:
		hulks.append(Transform3D(Basis.from_euler(Vector3(sin(at[1] * 3.0) * 0.5, at[1], cos(at[1] * 2.0) * 0.6)), at[0]))
	a.clearings = [Vector4(PLACE.x, PLACE.y, PLACE.z, 830), Vector4(HOME.x, HOME.y, HOME.z, 330), Vector4(0, 0, 1550, 130)]
	for at in hulks:
		_hulk(a, at)
		a.clearings.append(Vector4(at.origin.x, at.origin.y, at.origin.z, 150))
	a.scatter_rocks(38, 75, 16.0, 125.0, 0.5, 300.0)


## Half a warship.
static func _hulk(a: Arena, at: Transform3D) -> void:
	var steel := Color(0.40, 0.45, 0.52)
	var bits: Array[Piece] = [
		Piece.between(_rib(-95, 14, 12, 10), _rib(-20, 34, 26, 24)).painted(steel),
		Piece.between(_rib(-20, 34, 26, 24), _rib(62, 38, 28, 28)).painted(steel.darkened(0.25)),
		Piece.box(Vector3(6, 38, 10), Basis(Vector3.BACK, 0.12), Vector3(22, 26, 44)).painted(steel.lightened(0.1)),
		Piece.plate(PackedVector3Array([Vector3(30, 0, 0), Vector3(92, -8, 30), Vector3(88, -6, 58), Vector3(30, 0, 50)]), Vector3.UP, 6).painted(Color(0.70, 0.36, 0.16)),
		Piece.beam(Vector3(-20, 10, 58), Vector3(-26, 16, 96), 7).painted(Color(0.24, 0.22, 0.22)),
		Piece.beam(Vector3(14, -12, 58), Vector3(20, -22, 84), 9).painted(Color(0.24, 0.22, 0.22)),
	]
	for bit in bits:
		var sides := []
		for face in bit.faces:
			sides.append(at * face)
		a.pieces.append(Piece.from_faces(sides).painted(bit.paint))
	a.add_beacon(at * Vector3(-10, 4, 64), Color(1.0, 0.45, 0.15), 16.0, -1.0)
	a.add_beacon(at * Vector3(16, -10, 66), Color(1.0, 0.30, 0.10), 11.0, -1.0)


static func _build_home(a: Arena) -> void:
	var steel := Color(0.56, 0.62, 0.70)
	var dark := Color(0.26, 0.31, 0.39)
	var orange := Color(0.86, 0.46, 0.16)
	var o := HOME
	var add := func(piece: Piece) -> void: a.pieces.append(piece)
	# The hull is a box open at the front: four launch bays side by side.
	add.call(Piece.box(o + Vector3(0, 22, -15), Basis.IDENTITY, Vector3(190, 12, 230)).painted(steel))
	add.call(Piece.box(o + Vector3(0, -18, -15), Basis.IDENTITY, Vector3(190, 12, 230)).painted(dark))
	for x: float in [-92.0, -44.0, 0.0, 44.0, 92.0]:
		add.call(Piece.box(o + Vector3(x, 2, -20), Basis.IDENTITY, Vector3(7, 29, 212)).painted(orange if absf(x) > 90.0 else dark))
	add.call(Piece.box(o + Vector3(0, 2, 60), Basis.IDENTITY, Vector3(184, 28, 90)).painted(dark))
	add.call(Piece.between(_shift(_rib(95, 98, 28, 26), o), _shift(_rib(150, 62, 20, 18), o)).painted(steel))
	for x: float in [-40.0, 0.0, 40.0]:
		add.call(Piece.drum(o + Vector3(x, 0, 146), o + Vector3(x, 0, 172), 11, 14, 8).painted(dark))
		a.decor.append(Piece.drum(o + Vector3(x, 0, 171), o + Vector3(x, 0, 173.5), 11, 10, 8).painted(Color(0.4, 0.75, 1.0), true))
	# Bridge, mast and guns that no longer work
	add.call(Piece.box(o + Vector3(62, 42, 30), Basis.IDENTITY, Vector3(34, 30, 70)).painted(steel))
	add.call(Piece.box(o + Vector3(62, 64, 34), Basis.IDENTITY, Vector3(26, 16, 44)).painted(dark))
	add.call(Piece.beam(o + Vector3(62, 70, 44), o + Vector3(62, 112, 48), 4).painted(steel))
	a.decor.append(Piece.box(o + Vector3(62, 65, 11.4), Basis.IDENTITY, Vector3(22, 5, 1.4)).painted(Color(1.0, 0.86, 0.5), true))
	a.decor.append(Piece.box(o + Vector3(48.4, 65, 34), Basis.IDENTITY, Vector3(1.4, 5, 36)).painted(Color(1.0, 0.86, 0.5), true))
	a.decor.append(Piece.box(o + Vector3(-30, 28.4, -20), Basis.IDENTITY, Vector3(3, 1.2, 200)).painted(orange, true))
	for x: float in [-68.0, -22.0, 22.0, 68.0]: # light in each bay
		a.decor.append(Piece.box(o + Vector3(x, 14.6, -60), Basis.IDENTITY, Vector3(30, 2, 100)).painted(Color(0.75, 0.92, 1.0), true))
		a.decor.append(Piece.box(o + Vector3(x, -11.5, -60), Basis.IDENTITY, Vector3(3, 1.6, 134)).painted(orange, true))
	for side: float in [-1.0, 1.0]:
		add.call(Piece.plate(PackedVector3Array([o + Vector3(side * 95, 0, 40), o + Vector3(side * 150, -14, 96), o + Vector3(side * 150, -14, 132), o + Vector3(side * 90, 0, 124)]), Vector3.UP, 8).painted(orange))
		a.add_beacon(o + Vector3(side * 150, -8, 114), Color(0.3, 1.0, 0.5) if side > 0 else Color(1.0, 0.3, 0.25), 9.0, 0.7)
	a.add_beacon(o + Vector3(62, 114, 48), Color(1.0, 0.3, 0.25), 10.0, 0.8)


static func _shift(ring: PackedVector3Array, by: Vector3) -> PackedVector3Array:
	return Transform3D(Basis.IDENTITY, by) * ring
