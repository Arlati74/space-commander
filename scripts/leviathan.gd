class_name Leviathan
extends RefCounted
## A living thing 2.8 km long: where every part of it is at any time, and what of it is solid.
## Its head follows a trail made of short bends, and the body follows the head along the same
## trail, with waves running down it. The front is hollow: throat, and a chamber with the heart.
##
## Places on it are told by `d`, metres from the snout. A frame at some `d` has -Z toward the
## head. All depends only on the bends, the few numbers below and the time, so every copy of a
## match has it in the same place. Hunt decides what it does. No nodes.

const LENGTH := 2800.0
const NECK := 250.0 ## where the skull sits on the body
const NODE := 50.0 ## metres between two nodes of the spine
const NODES := 53 ## the first is one ahead of the neck
const SPAN := 100.0 ## length of a solid part of the body
const HOLLOW := 950.0 ## behind this it is solid all through
const HEART := 730.0
const HEART_SIZE := 34.0
const SORE_SIZE := 17.0
const VEIL := 310.0 ## shots from outside end here, inside the throat
const SORES: Array[Vector2] = [Vector2(590, 125), Vector2(960, 15), Vector2(1190, 255), Vector2(1400, 165), Vector2(1640, 60), Vector2(1870, 300), Vector2(2100, 190), Vector2(2330, 90)] ## d, and degrees from its right over its back
const PORES: Array[Vector2] = [Vector2(1080, 60), Vector2(1080, 120), Vector2(1720, 200), Vector2(1720, -20), Vector2(1980, 100), Vector2(1300, 80)] ## where parasites crawl out

# How wide it is on the outside and the inside, at some `d`
const GIRTH: Array[Vector2] = [Vector2(230, 98), Vector2(400, 120), Vector2(560, 135), Vector2(730, 142), Vector2(900, 137), Vector2(1150, 124), Vector2(1500, 105), Vector2(1900, 80), Vector2(2300, 52), Vector2(2600, 30), Vector2(2800, 13)]
const GULLET: Array[Vector2] = [Vector2(230, 64), Vector2(400, 66), Vector2(500, 74), Vector2(590, 102), Vector2(730, 113), Vector2(830, 98), Vector2(900, 58), Vector2(945, 2)]

# Half the width of its head, how high it is, and how far the palate is above the middle
const SKULL := [[35.0, 100.0, 100.0, 66.0], [-60.0, 106.0, 104.0, 58.0], [-150.0, 86.0, 80.0, 40.0], [-225.0, 56.0, 48.0, 20.0], [-285.0, 24.0, 18.0, 4.0]]
const HINGE := Vector3(0, -24, 10)
const DROP := 0.72 ## radians the jaw opens
const SPLAY := 0.30 ## and its halves part
const TILT := 0.24 ## while the skull tips back

const THRASHING := 6.0 ## seconds
const BEND := 60.0 ## metres of trail for each bend
const GRAIN := 15.0 ## and between two points of it
const STEEP := 0.75 ## radians up or down that it swims at most

const BACK := Color(0.23, 0.41, 0.50)
const FLANK := Color(0.32, 0.60, 0.64)
const BELLY := Color(0.74, 0.86, 0.76)
const BONE := Color(0.86, 0.84, 0.70)
const HORN := Color(0.46, 0.48, 0.52)
const FLESH := Color(0.66, 0.16, 0.22)
const GLOW := Color(0.25, 0.95, 0.90)
const RAGE := Color(1.0, 0.24, 0.16)


## Something that goes smoothly from one value to another.
class Ramp:
	var from := 0.0
	var to := 0.0
	var at := 0.0
	var seconds := 1.0

	func set_to(value: float) -> void:
		from = value
		to = value

	func go(value: float, time: float, lasts: float) -> void:
		from = value_at(time)
		to = value
		at = time
		seconds = lasts

	func value_at(time: float) -> float:
		return lerpf(from, to, smoothstep(0.0, 1.0, (time - at) / seconds))

	func put(b: StreamPeerBuffer) -> void:
		for v: float in [from, to, at, seconds]:
			b.put_float(v)

	func take(b: StreamPeerBuffer) -> void:
		from = b.get_float()
		to = b.get_float()
		at = b.get_float()
		seconds = maxf(b.get_float(), 0.01)


## A solid part of it, which rides on the spine at `d`.
class Limb extends MapMover:
	enum { BODY, SKULL, JAW, FIN }

	var beast: Leviathan
	var kind := BODY
	var d := 0.0
	var side := 0.0
	var rest := Transform3D.IDENTITY ## where its hinge is there
	var beat := 0.0 ## radians that a fin goes up and down
	var late := 0.0

	func pose(time: float) -> Transform3D:
		var at := beast.frame(d, time)
		match kind:
			SKULL: return at * Transform3D(Basis(Vector3.RIGHT, TILT * beast.gape(time)), Vector3.ZERO)
			JAW:
				var open := beast.gape(time)
				return at * Transform3D(Basis(Vector3.UP, -side * SPLAY * open) * Basis(Vector3.RIGHT, -DROP * open), HINGE) * Transform3D(Basis.IDENTITY, -HINGE)
			FIN: return at * rest * Transform3D(Basis(Vector3.BACK, side * beat * beast.vigour(time) * sin(1.05 * time - late)), Vector3.ZERO)
		return at

	func forget() -> void:
		_settled = Vector2(INF, INF)
		_seen_at = INF


var limbs: Array[Limb] = [] ## the body from front to back, then the head and the fins
var bends := PackedVector2Array() ## of the trail so far: how much it curves at the end of each, in radians per metre
var jaws := Ramp.new() ## 0 shut, 1 wide open
var calm := Ramp.new() ## 1 while it hangs almost still
var pace := 0.0 ## m/s at `pace_at`
var pace_goal := 0.0
var pace_gain := 20.0 ## m/s^2
var pace_at := 0.0
var gone := 0.0 ## metres of trail that its neck had covered then
var thrash_at := -99.0 ## when it last began to thrash
var inhaling := false ## pulls in whatever is in front of its mouth
var boulders: Array[Arena.Rock] = [] ## all there were in the beginning
var _points := PackedVector3Array()
var _ways := PackedVector3Array()
var _heading := Vector2.ZERO ## yaw and pitch at the end of the trail
var _frames := {} ## time -> the nodes then: places and directions


func _init() -> void:
	_build_body()
	_build_head()
	_build_fins()
	for limb in limbs:
		limb.beast = self
		limb.top_speed = 560.0
		limb.drawn = false # see LeviathanView
		limb.measure()
	reset()


## As in the beginning: curled around the middle of the field, far from the pilots.
func reset() -> void:
	bends.clear()
	_points = PackedVector3Array([Vector3.ZERO])
	_heading = Vector2(1.55, 0.0)
	_ways = PackedVector3Array([_way(_heading)])
	jaws.set_to(0.0)
	calm.set_to(0.0)
	thrash_at = -99.0
	inhaling = false
	for n in 5:
		add_bend(Vector2(-0.0002, 0.0))
	var curl := -0.0013
	while planned() < LENGTH + 400.0:
		add_bend(Vector2(curl, 0.00022 * sin(planned() / 260.0)))
	var shift := Vector3(100, 60, -1250) - _trail(LENGTH) # its neck there
	for i in _points.size():
		_points[i] += shift
	pace = 90.0
	pace_goal = 90.0
	pace_at = 0.0
	gone = LENGTH
	forget()


func forget() -> void:
	_frames.clear()
	for limb in limbs:
		limb.forget()


# The trail ------------------------------------------------------------------------------------

static func _way(heading: Vector2) -> Vector3:
	return Vector3(-sin(heading.x) * cos(heading.y), sin(heading.y), -cos(heading.x) * cos(heading.y))


## Metres of trail there are.
func planned() -> float:
	return (_points.size() - 1) * GRAIN


## The end of the trail: its place, and its yaw and pitch.
func trail_end() -> Vector3:
	return _points[-1]


func trail_heading() -> Vector2:
	return _heading


## The trail goes on, with its curve changing evenly to this one.
func add_bend(bend: Vector2) -> void:
	var before := bends[-1] if bends else Vector2.ZERO
	bends.append(bend)
	var steps := roundi(BEND / GRAIN)
	for n in steps:
		var curve := before.lerp(bend, (n + 0.5) / steps)
		var middle := _way(_heading + curve * GRAIN * 0.5)
		_heading += curve * GRAIN
		_points.append(_points[-1] + middle * GRAIN)
		_ways.append(_way(_heading))


## Where the trail is after so many metres. Past its end it goes straight on.
func _trail(far: float) -> Vector3:
	var at := far / GRAIN
	var i := clampi(floori(at), 0, _points.size() - 2)
	if at > _points.size() - 1:
		return _points[-1] + _ways[-1] * (far - planned())
	return _points[i].lerp(_points[i + 1], at - i)


## Metres that its neck has covered at a time.
func covered(time: float) -> float:
	var t := time - pace_at
	if t <= 0.0:
		return gone + pace * t
	var change := pace_goal - pace
	var until := minf(absf(change) / pace_gain, t)
	return gone + pace * until + 0.5 * signf(change) * pace_gain * until * until + pace_goal * (t - until)


func speed(time: float) -> float:
	return move_toward(pace, pace_goal, maxf(time - pace_at, 0.0) * pace_gain)


func swim_at(goal: float, gain: float, time: float) -> void:
	if goal == pace_goal and gain == pace_gain:
		return
	var there := covered(time)
	pace = speed(time)
	gone = there
	pace_at = time
	pace_goal = goal
	pace_gain = gain


# The spine -------------------------------------------------------------------------------------

func gape(time: float) -> float:
	return jaws.value_at(time)


## How much life is in its movements.
func vigour(time: float) -> float:
	return 1.0 - 0.85 * calm.value_at(time)


## Begins to thrash, or goes on with it.
func thrash(time: float) -> void:
	var t := (time - thrash_at) / THRASHING
	if t >= 1.0:
		thrash_at = time
	elif t > 0.5: # winds up again from where it is
		thrash_at = time - (1.0 - t) * THRASHING


## 0 to 1 while it thrashes.
func fury(time: float) -> float:
	var t := (time - thrash_at) / THRASHING
	return pow(sin(PI * t), 2.0) if t > 0.0 and t < 1.0 else 0.0


## The nodes of the spine at a time: [places, directions toward the head].
func spine(time: float) -> Array:
	if _frames.has(time):
		return _frames[time]
	if _frames.size() > 5:
		_frames.erase(_frames.keys()[0])
	var here := covered(time)
	var wave := vigour(time)
	var rage := fury(time) * wave
	var places := PackedVector3Array()
	places.resize(NODES)
	for i in NODES:
		var back := (i - 1) * NODE # metres behind the neck
		var far := here - back
		var at := _trail(far)
		var grown := smoothstep(150.0, 1500.0, back)
		if grown > 0.0:
			var way := _ways[clampi(roundi(far / GRAIN), 0, _ways.size() - 1)]
			var right := way.cross(Vector3.UP).normalized()
			var up := right.cross(way)
			at += up * grown * wave * (16.0 + back * 0.014) * sin(0.0066 * back - 1.05 * time)
			at += right * grown * wave * 14.0 * sin(0.0050 * back - 0.62 * time)
			if rage > 0.0:
				at += (right * sin(0.0078 * back - 2.3 * time) + up * 0.7 * sin(0.0061 * back - 1.9 * time + 1.0)) * grown * rage * 66.0
		places[i] = at
	var ways := PackedVector3Array()
	ways.resize(NODES)
	for i in NODES:
		ways[i] = (places[maxi(i - 1, 0)] - places[mini(i + 1, NODES - 1)]).normalized()
	_frames[time] = [places, ways]
	return _frames[time]


## Where the spine is, `d` metres from the snout, with the back of the beast up.
func frame(d: float, time: float) -> Transform3D:
	var nodes := spine(time)
	var at := clampf((d - NECK) / NODE + 1.0, 0.0, NODES - 1.001)
	var i := floori(at)
	var t := at - i
	var back: Vector3 = -(nodes[1][i] as Vector3).lerp(nodes[1][i + 1], t).normalized()
	var right := Vector3.UP.cross(back).normalized()
	return Transform3D(Basis(right, back.cross(right), back), (nodes[0][i] as Vector3).lerp(nodes[0][i + 1], t))


static func _along(row: Array[Vector2], d: float) -> float:
	for i in row.size() - 1:
		if d < row[i + 1].x:
			return lerpf(row[i].y, row[i + 1].y, clampf(smoothstep(row[i].x, row[i + 1].x, d) * 0.4 + 0.6 * (d - row[i].x) / (row[i + 1].x - row[i].x), 0.0, 1.0))
	return row[-1].y


static func girth(d: float) -> float:
	return _along(GIRTH, d)


static func gullet(d: float) -> float:
	return _along(GULLET, d)


## A place on its skin, in the frame at that `d`. The body is a little flatter than round.
static func on_skin(d: float, degrees: float, above := 0.0) -> Vector3:
	var a := deg_to_rad(degrees)
	var r := girth(d)
	return Vector3(cos(a) * (r + above), sin(a) * (r * 0.9 + above), 0)


## Is a place inside its mouth or throat? `deep` metres in front of the neck count as well.
func swallows(at: Vector3, time: float, deep := 215.0) -> bool:
	var local := frame(NECK, time).affine_inverse() * at
	if local.z > 0.0:
		return local.length() < HOLLOW and _down_the_throat(at, time)
	if local.z < -deep:
		return false
	var open := gape(time)
	var share := (local.z + 285.0) / 285.0 # 1 at the neck
	var wide := lerpf(20.0, 76.0, share)
	return absf(local.x) < wide and local.y < lerpf(4.0, 64.0, share) - local.z * tan(TILT * open) and local.y > -lerpf(4.0, 64.0, share) + local.z * tan(DROP * open)


## The throat bends with the body, so look at the closest piece of the spine.
func _down_the_throat(at: Vector3, time: float) -> bool:
	for n in 15:
		var d := NECK + n * NODE
		var local := frame(d, time).affine_inverse() * at
		if absf(local.z) <= NODE * 0.6:
			return Vector2(local.x, local.y).length() < gullet(d + local.z) + 6.0
	return false


## What it breathes in: the pull at a place, in m/s^2.
func breath(at: Vector3, time: float) -> Vector3:
	if not inhaling:
		return Vector3.ZERO
	var mouth := frame(NECK, time)
	var to := mouth * Vector3(0, -20, -120) - at
	var far := to.length()
	if far > 560.0 or far < 1.0 or (-to / far).dot(-mouth.basis.z) < 0.72:
		return Vector3.ZERO
	return to / far * 25.0 * smoothstep(560.0, 220.0, far) * gape(time)


# What is solid ------------------------------------------------------------------------------------

func _limb(kind: int, d: float) -> Limb:
	var limb := Limb.new()
	limb.kind = kind
	limb.d = d
	limbs.append(limb)
	return limb


static func _ring(d: float, z: float, sides: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for k in sides:
		out.append(on_skin(d, 360.0 * (k + 0.5) / sides) + Vector3(0, 0, z))
	return out


func _build_body() -> void:
	var d := NECK
	while d < LENGTH - 1.0:
		var limb := _limb(Limb.BODY, minf(d + SPAN * 0.5, LENGTH - NODE))
		var from := d - limb.d
		var to := from + SPAN
		var p := limb.solids.pieces
		if d < HOLLOW - 1.0: # eight slabs around nothing
			for k in 8:
				var ends: Array[PackedVector3Array] = []
				for z: float in [from - 11.0, to + 11.0]:
					var corner := PackedVector3Array()
					var inside := maxf(gullet(limb.d + z), 0.5) * 1.05
					for turn: float in [360.0 * (k - 0.5) / 8.0, 360.0 * (k + 0.5) / 8.0]:
						var a := deg_to_rad(turn)
						var skin := on_skin(limb.d + z, turn) + Vector3(0, 0, z)
						var inner := Vector3(cos(a) * inside, sin(a) * inside * 0.97, z)
						corner.append_array([inner, skin] if corner.is_empty() else [skin, inner])
					ends.append(corner)
				p.append(Piece.between(ends[0], ends[1]))
		else:
			p.append(Piece.between(_ring(limb.d + from, from, 10), _ring(limb.d + to, to, 10)))
		d += SPAN
	var heart := body_at(HEART) # it hangs on cords
	for k in 4:
		var out := Vector3(cos(TAU * (k + 0.5) / 4), sin(TAU * (k + 0.5) / 4), 0)
		var z := HEART - heart.d
		heart.solids.pieces.append(Piece.drum(out * HEART_SIZE * 0.8 + Vector3(0, 0, z), out * 112.0 + Vector3(0, 0, z + (18.0 if k % 2 else -18.0)), 5.5, 9.0, 6).painted(FLESH.lightened(0.15)))
	for n in 23: # thorns along the back
		var at := 330.0 + n * 100.0
		var limb := body_at(at)
		var tall := girth(at) * 0.52 + 8.0
		var foot := on_skin(at, 90.0, -7.0) + Vector3(0, 0, at - limb.d)
		limb.solids.pieces.append(Piece.drum(foot, foot + Vector3(0, tall, tall * 1.15), 5.0 + tall * 0.17, 0.6, 5).painted(HORN if n % 2 else BONE.darkened(0.25)))


## The solid part of the body around some `d`.
func body_at(d: float) -> Limb:
	return limbs[clampi(floori((d - NECK) / SPAN), 0, roundi((LENGTH - NECK) / SPAN - 0.51))]


func _build_head() -> void:
	var skull := _limb(Limb.SKULL, NECK)
	var p := skull.solids.pieces
	for n in SKULL.size() - 1:
		var roof: Array[PackedVector3Array] = []
		var walls: Array[PackedVector3Array] = []
		for row: Array in [SKULL[n], SKULL[n + 1]]:
			var z: float = row[0]
			var w: float = row[1]
			var h: float = row[2]
			var low: float = row[3]
			roof.append(PackedVector3Array([Vector3(w * 0.80, h * 0.74, z), Vector3(w * 0.34, h, z), Vector3(-w * 0.34, h, z), Vector3(-w * 0.80, h * 0.74, z), Vector3(-w * 0.76, low, z), Vector3(w * 0.76, low, z)]))
			walls.append(PackedVector3Array([Vector3(w, 0, z), Vector3(w, h * 0.55, z), Vector3(w * 0.79, h * 0.76, z), Vector3(w * 0.75, 0, z)]))
		p.append(Piece.between(roof[0], roof[1]).painted(BACK if n % 2 else BACK.lightened(0.06)))
		p.append(Piece.between(walls[0], walls[1]).painted(FLANK.darkened(0.1 * (n % 2))))
		p.append(Piece.between(_flip(walls[0]), _flip(walls[1])).painted(FLANK.darkened(0.1 * (n % 2))))
	for side: float in [-1.0, 1.0]:
		for n in 3: # a crown of horns
			var at := Vector3(side * (28.0 + n * 32.0), 92.0 - n * 13.0, -20.0 - n * 10.0)
			p.append(Piece.drum(at, at + Vector3(side * (20.0 + n * 24.0), 74.0 - n * 16.0, 96.0 - n * 6.0), 15.0 - n * 2.0, 0.6, 6).painted(BONE.darkened(0.12 * n)))
		for n in 3: # eyes
			var z := -92.0 - n * 34.0
			var eye := _side_of(z, 0.42)
			var out := Vector3(side, 0.25, -0.25).normalized()
			skull.decor.append(Piece.drum(Vector3(side * (eye.x - 5.0), eye.y, z), Vector3(side * (eye.x - 5.0), eye.y, z) + out * 9.0, 11.0 - n * 2.0, 6.0 - n, 7).painted(RAGE.lerp(Color(1.0, 0.85, 0.25), 0.55), true))
			skull.decor.append(Piece.beam(Vector3(side * (eye.x - 2.0), eye.y + 12.0, z + 14.0), Vector3(side * (eye.x + 1.0), eye.y + 13.0, z - 13.0), 8.0).painted(HORN))
		for n in 7: # teeth
			p.append(_tooth(side, -84.0 - n * 29.0, -1.0, 27.0 - n * 1.6))
		var jaw := _limb(Limb.JAW, NECK)
		jaw.side = side
		var j := jaw.solids.pieces
		for n in SKULL.size() - 1:
			var floors: Array[PackedVector3Array] = []
			var cheeks: Array[PackedVector3Array] = []
			for row: Array in [SKULL[n], SKULL[n + 1]]:
				var z: float = row[0] - (14.0 if row[0] > 0.0 else 0.0)
				var w: float = side * row[1] * 0.97
				var h: float = row[2] * 0.86
				var low: float = row[3] * 0.94
				floors.append(PackedVector3Array([Vector3(0, -low, z), Vector3(w * 0.76, -low, z), Vector3(w * 0.80, -h * 0.76, z), Vector3(w * 0.34, -h, z), Vector3(0, -h, z)]))
				cheeks.append(PackedVector3Array([Vector3(w, -1, z), Vector3(w, -h * 0.55, z), Vector3(w * 0.79, -h * 0.78, z), Vector3(w * 0.75, -1, z)]))
			j.append(Piece.between(floors[0], floors[1]).painted(BELLY.darkened(0.12 * (n % 2))))
			j.append(Piece.between(cheeks[0], cheeks[1]).painted(FLANK.lerp(BELLY, 0.35 + 0.1 * (n % 2))))
		for n in 7:
			j.append(_tooth(side, -70.0 - n * 29.0, 1.0, 25.0 - n * 1.5))
		for n in 5:
			var z := -50.0 - n * 42.0
			var spot := _side_of(z, 0.3)
			jaw.decor.append(Piece.drum(Vector3(side * spot.x * 0.95, -spot.y, z), Vector3(side * (spot.x * 0.97 + 3.0), -spot.y, z), 6.0, 4.0, 6).painted(GLOW, true))


static func _flip(ring: PackedVector3Array) -> PackedVector3Array:
	var out := PackedVector3Array()
	for q in ring:
		out.append(Vector3(-q.x, q.y, q.z))
	return out


## The side of the head: how far out, and how high at this share of its height.
static func _side_of(z: float, share: float) -> Vector2:
	for n in SKULL.size() - 1:
		if z > SKULL[n + 1][0]:
			var t: float = (z - SKULL[n][0]) / (SKULL[n + 1][0] - SKULL[n][0])
			return Vector2(lerpf(SKULL[n][1], SKULL[n + 1][1], t), lerpf(SKULL[n][2], SKULL[n + 1][2], t) * share)
	return Vector2(SKULL[-1][1], SKULL[-1][2] * share)


static func _tooth(side: float, z: float, up: float, tall: float) -> Piece:
	var x := side * _side_of(z, 0.0).x * (0.90 if up < 0.0 else 0.82)
	return Piece.drum(Vector3(x, -up * 5.0, z), Vector3(x * 0.96, up * tall, z - 7.0), 7.0, 0.7, 5).painted(BONE)


func _build_fins() -> void:
	for side: float in [-1.0, 1.0]:
		_fin(450.0, side, -12.0, 1.0, 0.34, 0.4)
		_fin(1500.0, side, -8.0, 0.52, 0.42, 1.9)
		var fluke := _limb(Limb.FIN, LENGTH - 65.0)
		fluke.side = side
		fluke.beat = 0.30
		fluke.late = 3.4
		var p := fluke.solids.pieces
		p.append(Piece.plate(PackedVector3Array([Vector3(0, 0, -42), Vector3(side * 120, 0, 12), Vector3(side * 112, 0, 92), Vector3(0, 0, 40)]), Vector3.UP, 12).painted(BACK))
		p.append(Piece.plate(PackedVector3Array([Vector3(side * 118, 0, 11), Vector3(side * 235, 0, 112), Vector3(side * 232, 0, 138), Vector3(side * 110, 0, 92)]), Vector3.UP, 7).painted(FLANK))


func _fin(d: float, side: float, low: float, size: float, beat: float, late: float) -> void:
	var fin := _limb(Limb.FIN, d)
	fin.side = side
	fin.beat = beat
	fin.late = late
	fin.rest = Transform3D(Basis(Vector3.BACK, -side * 0.22), Vector3(side * girth(d) * 0.88, low, 0))
	var at := func(x: float, z: float) -> Vector3: return Vector3(side * x, 0, z) * size
	var p := fin.solids.pieces
	p.append(Piece.plate(PackedVector3Array([at.call(-14, -62), at.call(150, -8), at.call(142, 112), at.call(-14, 66)]), Vector3.UP, 15.0 * size + 2.0).painted(BACK.lightened(0.05)))
	p.append(Piece.plate(PackedVector3Array([at.call(148, -9), at.call(290, 92), at.call(262, 146), at.call(140, 112)]), Vector3.UP, 9.0 * size + 2.0).painted(FLANK))
	p.append(Piece.plate(PackedVector3Array([at.call(286, 88), at.call(372, 208), at.call(364, 220), at.call(258, 147)]), Vector3.UP, 5.0 * size + 2.0).painted(FLANK.lightened(0.1)))
	for n in 4: # light along the bones in it
		fin.decor.append(Piece.beam(at.call(24, -40 + n * 27) + Vector3(0, 8.0 * size + 1.4, 0), at.call(142, 6 + n * 27) + Vector3(0, 8.0 * size + 1.4, 0), 2.4).painted(GLOW, true))


# The map around it ----------------------------------------------------------------------------------

static func build_map(a: Arena) -> void:
	var beast := Leviathan.new()
	a.leviathan = beast
	for limb in beast.limbs:
		a.movers.append(limb)
	Carrier.build_home(a)
	a.spawn = Carrier.launch(0)
	a.duel_spawns = [Carrier.launch(0), Carrier.launch(1)]
	var home := Carrier.HOME
	a.clearings = [Vector4(home.x, home.y, home.z, 330), Vector4(0, -60, 1700, 210)]
	a.scatter_rocks(77, 74, 20.0, 150.0, 0.5, 150.0)
	beast.boulders = a.rocks.duplicate()


## It swims through a rock, and that is the end of the rock.
func crush(a: Arena, index: int) -> void:
	a.rocks.erase(boulders[index])


func restore(a: Arena) -> void:
	if a.rocks.size() != boulders.size():
		a.rocks.clear()
		a.rocks.append_array(boulders)
