class_name KeyArt
extends RefCounted
## What the living keys of Jupiter are drawn with: their brass, the little key a swarm is
## made of, and the face of the big ones, to be put on any flat disc.
##
## How the pieces of a big face go together, in the same space, with R the face's radius:
##   KeyArt.face(kit, at, R, mood, false)                  into the mesh of the key
##   KeyArt.eye(R * EYE_SIZE[i]) at  sockets(R, mood)[i]   turn it to look; +Z is ahead
##   KeyArt.jaw(R, mood)         at  jaw_hinge(R)          rotation.x from 0 (shut) to JAW_OPEN
## The kit must not mirror, or the face comes out twice.

const BRASS := Color("e8b94a")
const PALE_BRASS := Color("ffe08a") ## worn edges, lips and brows
const OLD_BRASS := Color("b27c30")
const GROOVE := Color("4a2c16")
const BONE := Color("f0dfae") ## teeth
const EYE := Color("fff3cf")
const EYE_EDGE := Color("e8902c") ## where an eye sinks into its socket
const THROAT := Color("120608")
const GULLET := Color("5c1a14") ## the mouth near its lips

const EYE_SIZE: Array[float] = [0.235, 0.165] ## radius of each eyeball, of the face's
const JAW_OPEN := 0.42 ## radians

enum { GRINNING, SCREAMING }

## Two of the eyes and the mouth of each mood, for a face of radius 1.
const EYES: Array = [[Vector2(-0.36, 0.25), Vector2(0.37, 0.27)], [Vector2(-0.37, 0.27), Vector2(0.37, 0.27)]]
const MOUTH: Array[Dictionary] = [
	{"wide": 0.68, "corner": -0.14, "top": -0.33, "low": -0.72, "teeth": 11},
	{"wide": 0.50, "corner": -0.38, "top": -0.17, "low": -0.80, "teeth": 9},
]
const BITS: Array[float] = [0.62, 0.95, 0.55, 1.0, 0.72, 0.5, 0.9, 0.66, 1.0, 0.58, 0.85, 0.7] ## how deep a key is cut, tooth by tooth


## One key of a swarm: 9 m long, flying blade first toward -Z.
static func swarm_mesh() -> ArrayMesh:
	var k := MeshKit.new()
	k.shade_variation = 0.07
	# The bow, thick in the middle
	var rings := []
	for r: Array in [[-0.62, 1.62], [0.0, 2.2], [0.62, 1.62]]:
		var ring := PackedVector3Array()
		for i in 7:
			var a := TAU * i / 7 + PI
			ring.append(Vector3(r[0], sin(a) * r[1], 2.35 + cos(a) * r[1]))
		rings.append(ring)
	k.loft(rings, BRASS)
	# The blade: a flat bar with a point, and what is cut into it
	_wedge(k, [Vector2(0.4, 0.75), Vector2(-3.7, 0.75), Vector2(-4.5, 0.15), Vector2(0.4, -0.1)], 0.3, PALE_BRASS)
	for t: Array in [[-3.55, 0.62, 0.95], [-2.35, 0.62, 1.4], [-1.05, 0.62, 1.05]]:
		_tooth(k, t[0], t[1], t[2])
	k.mirror = true
	# One big eye and one small on each side, bulging so far that they are seen from ahead
	_bead(k, Vector3(0.62, 0.62, 1.55), 0.78, 0.62)
	_spot(k, Vector3(0.62, 0.72, 3.1), 0.42)
	k.face(PackedVector3Array([Vector3(0.7, 1.75, 2.6), Vector3(0.6, 1.45, 0.75), Vector3(1.4, 0.8, 0.6), Vector3(1.4, 1.2, 1.9)]), Vector3(0, -9, 2), OLD_BRASS) # a brow in anger
	# A mouth with key teeth
	var side := Vector3(-100, 0, 0)
	k.face(PackedVector3Array([Vector3(0.65, -0.3, 0.95), Vector3(0.65, -0.35, 3.75), Vector3(0.65, -1.25, 2.9), Vector3(0.65, -1.3, 1.7)]), side, THROAT)
	for z: float in [1.2, 2.0, 2.8]:
		k.face(PackedVector3Array([Vector3(0.68, -0.28, z), Vector3(0.68, -0.32, z + 0.62), Vector3(0.68, -0.95, z + 0.31)]), side, BONE)
	# Legs, too thin to be seen from the edge
	for n in 2:
		var z := 1.2 + n * 1.7
		for back: bool in [false, true]:
			k.face(PackedVector3Array([Vector3(0.5, -1.5, z), Vector3(0.5, -1.5, z + 0.35), Vector3(1.9, -3.4, z - 0.7 + n * 1.5)]), Vector3(0, 100 if back else -100, 0), OLD_BRASS)
	return k.commit()


## For a MultiMesh of keys: brass that shines, and every key wriggles in its own time.
static func swarm_material() -> ShaderMaterial:
	var m := Style.key(0.25)
	m.set_shader_parameter("metal", 0.9)
	m.set_shader_parameter("gloss", 0.7)
	return m


## A flat convex outline in (z, y), as thick as twice `half`, open where it begins.
static func _wedge(k: MeshKit, outline: Array, half: float, color: Color) -> void:
	var left := PackedVector3Array()
	var right := PackedVector3Array()
	for p: Vector2 in outline:
		left.append(Vector3(-half, p.y, p.x))
		right.append(Vector3(half, p.y, p.x))
	var middle := Vector3(0, 0.3, -2)
	k.face(left, middle, color)
	k.face(right, middle, color)
	for i in outline.size() - 1: # the last side is inside the bow
		k.face(PackedVector3Array([left[i], left[i + 1], right[i + 1], right[i]]), middle, color)


static func _tooth(k: MeshKit, z: float, half: float, deep: float) -> void:
	var a := Vector3(0.22, 0.0, z - half)
	var b := Vector3(0.22, 0.0, z + half)
	var tip := Vector3(0.22, -deep, z - half * 0.35)
	var flip := Vector3(-1, 1, 1)
	var middle := Vector3(0, -deep * 0.3, z)
	k.face(PackedVector3Array([a, b, tip]), middle, BRASS)
	k.face(PackedVector3Array([a * flip, b * flip, tip * flip]), middle, BRASS)
	k.face(PackedVector3Array([a, tip, tip * flip, a * flip]), middle, PALE_BRASS)
	k.face(PackedVector3Array([b, tip, tip * flip, b * flip]), middle, OLD_BRASS)


## A lit four sided eye on the +X side, with a pupil that looks ahead and out.
static func _bead(k: MeshKit, at: Vector3, r: float, out: float) -> void:
	var foot := PackedVector3Array()
	var top := PackedVector3Array()
	for c: Vector2 in [Vector2(1, 0.1), Vector2(0, 1), Vector2(-1, 0), Vector2(0, -1)]:
		foot.append(at + Vector3(-0.25, c.y * r, -c.x * r))
		top.append(at + Vector3(out, c.y * r * 0.5, -c.x * r * 0.5 - 0.1))
	for i in 4:
		k.face(PackedVector3Array([foot[i], foot[(i + 1) % 4], top[(i + 1) % 4], top[i]]), at, EYE, true)
	k.face(top, at, EYE, true)
	var ahead := (foot[0] + foot[1] + top[1] + top[0]) / 4.0 # on the pane that faces forward
	k.face(PackedVector3Array([ahead + Vector3(0.12, 0.14, -0.05), ahead + Vector3(0.2, -0.2, 0.02), ahead + Vector3(-0.12, -0.05, -0.2)]), at, THROAT)
	var flat := at + Vector3(out + 0.03, 0, -0.12)
	k.face(PackedVector3Array([flat + Vector3(0, 0.2, 0.05), flat + Vector3(0, -0.12, 0.2), flat + Vector3(0, -0.1, -0.2)]), at, THROAT)


static func _spot(k: MeshKit, at: Vector3, r: float) -> void:
	var side := at - Vector3(100, 0, 0)
	k.face(PackedVector3Array([at + Vector3(0.08, r, 0), at + Vector3(0.08, 0, r), at + Vector3(0.08, -r, 0), at + Vector3(0.08, 0, -r)]), side, EYE, true)
	k.face(PackedVector3Array([at + Vector3(0.12, r * 0.4, -r * 0.1), at + Vector3(0.12, -r * 0.3, r * 0.2), at + Vector3(0.12, -r * 0.2, -r * 0.45)]), side, THROAT)


## Adds the face of a big key to a disc of this radius, whose front is z = 0 and looks along
## +Z. The sockets are empty: see `sockets` and `eye`. Leave the jaw out where it has to move.
static func face(kit: MeshKit, at: Transform3D, radius: float, mood: int, with_jaw := true) -> void:
	var on := at.scaled_local(Vector3.ONE * radius)
	var m := MOUTH[mood]
	var eyes := EYES[mood] as Array
	for i in 2:
		_socket(kit, on, eyes[i], EYE_SIZE[i])
	if mood == GRINNING: # one brow down in malice, the other up in disbelief
		_ridge(kit, on, [Vector2(-0.70, 0.52), Vector2(-0.52, 0.56), Vector2(-0.30, 0.47), Vector2(-0.10, 0.27)], [0.07, 0.15, 0.17, 0.10], 0.27, PALE_BRASS, OLD_BRASS)
		_ridge(kit, on, [Vector2(0.14, 0.50), Vector2(0.29, 0.62), Vector2(0.48, 0.62), Vector2(0.66, 0.48)], [0.08, 0.12, 0.11, 0.05], 0.2, PALE_BRASS, OLD_BRASS)
	else: # both pulled down to the nose
		_ridge(kit, on, [Vector2(-0.72, 0.62), Vector2(-0.52, 0.62), Vector2(-0.28, 0.50), Vector2(-0.09, 0.27)], [0.06, 0.14, 0.17, 0.11], 0.27, PALE_BRASS, OLD_BRASS)
		_ridge(kit, on, [Vector2(0.72, 0.58), Vector2(0.52, 0.58), Vector2(0.28, 0.47), Vector2(0.09, 0.25)], [0.06, 0.14, 0.17, 0.11], 0.27, PALE_BRASS, OLD_BRASS)
		for x: float in [-0.05, 0.05]:
			_ridge(kit, on, [Vector2(x, 0.40), Vector2(x * 1.4, 0.56)], [0.05, 0.03], 0.08, BRASS, OLD_BRASS) # frown
	for side: float in [-1.0, 1.0]: # wrinkles outside the eyes
		for n in 3:
			var from := Vector2(side * 0.70, 0.30 - n * 0.10)
			_ridge(kit, on, [from, from + Vector2(side * (0.13 - n * 0.015), 0.05 - n * 0.05)], [0.035, 0.015], 0.03, OLD_BRASS, GROOVE)
	_keyhole(kit, on, Vector2(0.02, 0.03) if mood == GRINNING else Vector2(0, 0.06), 0.075)
	# The dark of the mouth, deeper toward the middle; the plates lie one over the other
	for layer: Array in [[1.0, 0.012, GULLET], [0.86, 0.024, GULLET.lerp(THROAT, 0.6)], [0.70, 0.036, THROAT]]:
		_fill(kit, on, _mouth_line(m, true, 14, layer[0]), _mouth_line(m, false, 14, layer[0]), layer[1], layer[2])
	var top := _mouth_line(m, true, 14, 1.0)
	_ridge(kit, on, top, [0.05, 0.10, 0.12, 0.10, 0.05], 0.17, PALE_BRASS, OLD_BRASS, 0.045)
	_teeth(kit, on, m, true, 0.0)
	# Cheeks pushed up by the corners of the mouth
	for side: float in [-1.0, 1.0]:
		var corner := Vector2(side * (m.wide + 0.03), m.corner)
		_ridge(kit, on, [corner + Vector2(-side * 0.07, 0.10), corner + Vector2(side * 0.05, 0.02), corner + Vector2(side * 0.03, -0.14)], [0.04, 0.08, 0.03], 0.15, BRASS, OLD_BRASS)
	_stamp(kit, on, "DO NOT DUPLICATE", 0.88, 0.1)
	if with_jaw:
		_jaw(kit, on, m)


## The middles of the two eyeballs, in the space of the face. The first is the big one.
static func sockets(radius: float, mood := GRINNING) -> Array[Vector3]:
	var out: Array[Vector3] = []
	for i in 2:
		var p: Vector2 = EYES[mood][i]
		out.append(Vector3(p.x, p.y, -EYE_SIZE[i] * 0.25) * radius)
	return out


## Where to put the jaw, in the space of the face: level with the chin but well inside
## the key, so that turning the jaw about X lowers it, past the rim when wide open.
static func jaw_hinge(radius: float) -> Vector3:
	return Vector3(0, -0.72, -0.55) * radius


## The chin with the lower lip and teeth, for a face of this radius. Its origin is the hinge.
## Turn it by up to JAW_OPEN about X and the mouth opens.
static func jaw(radius: float, mood := GRINNING) -> ArrayMesh:
	var kit := MeshKit.new()
	_jaw(kit, Transform3D(Basis.IDENTITY.scaled(Vector3.ONE * radius), -jaw_hinge(radius)), MOUTH[mood])
	return kit.commit()


## An eyeball of this radius that glows and looks along its own +Z.
static func eye(radius: float) -> Node3D:
	var kit := MeshKit.new()
	kit.shade_variation = 0.02
	const SIDES := 24
	var rings := [ # angle from where it looks, colour from there on
		[2.2, EYE_EDGE.darkened(0.5)], [1.75, EYE_EDGE], [1.35, EYE_EDGE.lerp(EYE, 0.6)], [1.0, EYE], [0.7, EYE], [0.42, EYE_EDGE.lightened(0.1)], [0.33, THROAT]]
	for r in rings.size() - 1:
		_band(kit, Transform3D.IDENTITY, Vector2(sin(rings[r][0]), cos(rings[r][0])) * radius, Vector2(sin(rings[r + 1][0]), cos(rings[r + 1][0])) * radius, SIDES, rings[r][1], true)
	var last: float = rings[-1][0]
	_band(kit, Transform3D.IDENTITY, Vector2(sin(last), cos(last)) * radius, Vector2(0, 1.02) * radius, SIDES, Color.BLACK)
	for v in 7: # veins that creep in from the edge
		var a := TAU * (v + 0.3 * sin(v * 5.0)) / 7
		var line := PackedVector3Array()
		for p: Vector3 in [Vector3(1.45, a - 0.09, 1.012), Vector3(1.45, a + 0.09, 1.012), Vector3(1.0, a + 0.12 * sin(v * 3.0), 1.012), Vector3(0.72, a + 0.25 * sin(v * 3.0), 1.012)]:
			line.append(Vector3(cos(p.y) * sin(p.x), sin(p.y) * sin(p.x), cos(p.x)) * p.z * radius)
		for part: Array in [[line[0], line[1], line[2]], [line[1], line[3], line[2]]]:
			kit.face(PackedVector3Array(part), Vector3.ZERO, Color("c8401c"), true)
	kit.box(Transform3D(Basis.IDENTITY.rotated(Vector3.BACK, 0.4), Vector3(-0.13, 0.15, 1.0) * radius), Vector3(0.11, 0.11, 0.06) * radius, Color.WHITE, true) # a glint
	var ball := MeshInstance3D.new()
	ball.mesh = kit.commit()
	ball.material_override = Style.hull(0.0, Color.WHITE, radius, 1.2)
	ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	var out := Node3D.new()
	out.add_child(ball)
	return out


## A dark bowl in a thick ring.
static func _socket(k: MeshKit, on: Transform3D, middle: Vector2, r: float) -> void:
	var at := on.translated_local(Vector3(middle.x, middle.y, 0))
	_band(k, at, Vector2(r * 1.5, -0.01), Vector2(r * 1.32, 0.09), 20, OLD_BRASS)
	_band(k, at, Vector2(r * 1.32, 0.09), Vector2(r * 1.14, 0.10), 20, BRASS)
	_band(k, at, Vector2(r * 1.14, 0.10), Vector2(r * 0.98, 0.012), 20, GROOVE, false, true)
	_band(k, at, Vector2(r * 1.02, 0.012), Vector2(0, 0.012), 20, THROAT)


## The nose: a keyhole with a raised edge.
static func _keyhole(k: MeshKit, on: Transform3D, middle: Vector2, r: float) -> void:
	for layer: Array in [[1.75, 0.05, OLD_BRASS], [1.4, 0.07, PALE_BRASS], [1.0, 0.085, THROAT]]:
		var s: float = layer[0]
		var disc := PackedVector2Array()
		for i in 12:
			disc.append(middle + Vector2.from_angle(TAU * i / 12) * r * s)
		var edge := r * (s - 1.0)
		var skirt := PackedVector2Array([middle + Vector2(-r * 0.45 - edge * 0.8, 0), middle + Vector2(r * 0.45 + edge * 0.8, 0),
			middle + Vector2(r * 0.85 + edge, -r * 2.5 - edge), middle + Vector2(-r * 0.85 - edge, -r * 2.5 - edge)])
		for shape: PackedVector2Array in [disc, skirt]:
			_block(k, on, shape, 0.0, layer[1], layer[2])


## Points along a lip from left to right; `size` less than 1 draws it in toward the middle.
static func _mouth_line(m: Dictionary, upper: bool, steps: int, size: float) -> Array:
	var out := []
	var middle: float = (m.top + m.low) * 0.5
	for i in steps + 1:
		var x := lerpf(-1.0, 1.0, float(i) / steps)
		out.append(Vector2(x * m.wide * size, lerpf(middle, _lip(m, upper, x), size)))
	return out


## Height of a lip at x, from -1 to 1 across the mouth.
static func _lip(m: Dictionary, upper: bool, x: float) -> float:
	var y: float = m.top if upper else m.low
	return lerpf(y, m.corner, pow(absf(x), 2.0 if upper else 2.6))


## Teeth cut like a key: no two next to each other equally long.
static func _teeth(k: MeshKit, on: Transform3D, m: Dictionary, upper: bool, lift: float) -> void:
	var count: int = m.teeth if upper else m.teeth - 1
	for n in count:
		var a := lerpf(-0.93, 0.93, (n + 0.06) / count)
		var b := lerpf(-0.93, 0.93, (n + 0.94) / count)
		var mid := (a + b) * 0.5
		var gap := _lip(m, true, mid) - _lip(m, false, mid)
		var long := minf(gap * 0.52, 0.215) * BITS[(n * 5 + (0 if upper else 3)) % BITS.size()] * (-1.0 if upper else 1.0)
		var root := 0.02 * (1.0 if upper else -1.0)
		var bite := (b - a) * m.wide as float
		var skew := bite * (0.12 if n % 2 else -0.12)
		_block(k, on, PackedVector2Array([Vector2(a * m.wide, _lip(m, upper, a) + root), Vector2(b * m.wide, _lip(m, upper, b) + root),
			Vector2(mid * m.wide + skew + bite * 0.27, _lip(m, upper, mid) + long), Vector2(mid * m.wide + skew - bite * 0.27, _lip(m, upper, mid) + long)]),
			lift + 0.04, lift + 0.12, BONE if n % 4 else PALE_BRASS)


static func _jaw(k: MeshKit, on: Transform3D, m: Dictionary) -> void:
	_teeth(k, on, m, false, 0.02)
	# The dark behind the lower teeth comes along, over the brass the open mouth uncovers
	var gum := _mouth_line(m, false, 14, 0.97)
	_fill(k, on, gum.map(func(p: Vector2) -> Vector2: return Vector2(p.x, lerpf(p.y, _lip(m, true, p.x / m.wide), 0.92))), gum, 0.038, THROAT)
	var lip := _mouth_line(m, false, 14, 1.0)
	_ridge(k, on, lip.slice(1, 14), [0.05, 0.13, 0.17, 0.13, 0.05], 0.2, PALE_BRASS, OLD_BRASS, -0.06)
	# A chin like the shoulder of a key
	_block(k, on, PackedVector2Array([Vector2(-0.17, m.low - 0.05), Vector2(0.17, m.low - 0.05), Vector2(0.12, m.low - 0.19), Vector2(-0.12, m.low - 0.19)]), -0.2, 0.245, BRASS)


## Flat letters round the top of the face, as stamped on keys that must not be copied.
static func _stamp(k: MeshKit, on: Transform3D, words: String, r: float, tall: float) -> void:
	var font := preload("res://fonts/barlow-condensed-latin-700-normal.woff2")
	var step := tall * 0.62
	for i in words.length():
		if words[i] == " ":
			continue
		var letter := TextMesh.new()
		letter.text = words[i]
		letter.font = font
		letter.font_size = 32
		letter.pixel_size = tall / 24.0
		letter.depth = 0.0
		letter.curve_step = 4.0
		var turn := -(i - (words.length() - 1) * 0.5) * step / r
		var place := on * Transform3D(Basis(Vector3.BACK, turn), Vector3(-sin(turn) * r, cos(turn) * r, 0.015))
		var points: PackedVector3Array = letter.surface_get_arrays(0)[Mesh.ARRAY_VERTEX]
		var order: PackedInt32Array = letter.surface_get_arrays(0)[Mesh.ARRAY_INDEX]
		for n in range(0, order.size(), 3):
			var tri := PackedVector3Array([place * points[order[n]], place * points[order[n + 1]], place * points[order[n + 2]]])
			k.face(tri, place * Vector3(0, 0, -100), GROOVE)


## One ring of a turned shape round the +Z axis, from (radius, height) to the next.
static func _band(k: MeshKit, at: Transform3D, a: Vector2, b: Vector2, sides: int, color: Color, lit := false, inward := false) -> void:
	for i in sides:
		var p := Vector2.from_angle(TAU * i / sides)
		var q := Vector2.from_angle(TAU * (i + 1) / sides)
		var points := PackedVector3Array([at * Vector3(p.x * a.x, p.y * a.x, a.y), at * Vector3(q.x * a.x, q.y * a.x, a.y), at * Vector3(q.x * b.x, q.y * b.x, b.y), at * Vector3(p.x * b.x, p.y * b.x, b.y)])
		var flat := is_equal_approx(a.y, b.y)
		var far := (p + q) * 2.0 * maxf(a.x, b.x) if inward else Vector2.ZERO
		k.face(points, at * Vector3(far.x, far.y, minf(a.y, b.y) - (1.0 if flat or inward else 0.0)), color, lit)


## A flat plate between two lines of as many points.
static func _fill(k: MeshKit, on: Transform3D, above: Array, below: Array, z: float, color: Color) -> void:
	for i in above.size() - 1:
		k.face(PackedVector3Array([_up(on, above[i], z), _up(on, above[i + 1], z), _up(on, below[i + 1], z), _up(on, below[i], z)]), on * Vector3(0, 0, -9), color)


## A convex outline raised from z to z.
static func _block(k: MeshKit, on: Transform3D, outline: PackedVector2Array, low: float, high: float, color: Color) -> void:
	var middle := Vector2.ZERO
	for p in outline:
		middle += p / outline.size()
	var core := _up(on, middle, (low + high) * 0.5)
	var top := PackedVector3Array()
	for i in outline.size():
		var a := outline[i]
		var b := outline[(i + 1) % outline.size()]
		top.append(_up(on, a, high))
		k.face(PackedVector3Array([_up(on, a, low), _up(on, b, low), _up(on, b, high), _up(on, a, high)]), core, color.darkened(0.25))
	k.face(top, core, color)


## A roof of metal along a line: lips, brows and wrinkles. `widths` are spread over its length;
## `aside` moves its crest off the line. The side below it is in shadow, so darker.
static func _ridge(k: MeshKit, on: Transform3D, line: Array, widths: Array, high: float, color: Color, under: Color, aside := 0.0) -> void:
	var rows := []
	for i in line.size():
		var along := ((line[mini(i + 1, line.size() - 1)] as Vector2) - (line[maxi(i - 1, 0)] as Vector2)).normalized()
		var out := along.orthogonal() * (-1.0 if along.orthogonal().y < 0.0 else 1.0) # upward
		if absf(out.y) < 0.2:
			out = along.orthogonal() * signf(along.orthogonal().x * (line[i] as Vector2).x)
		var t := float(i) / (line.size() - 1) * (widths.size() - 1)
		var w: float = lerpf(widths[floori(t)], widths[ceili(t)], t - floorf(t)) * 0.5
		var h := high * clampf(w * 2.0 / (widths.max() as float), 0.35, 1.0)
		var mid := (line[i] as Vector2) + out * aside
		rows.append([_up(on, mid + out * w, -0.01), _up(on, mid + out * w * 0.45, h), _up(on, mid - out * w * 0.45, h * 0.93), _up(on, mid - out * w, -0.01)])
	for i in rows.size() - 1:
		var a: Array = rows[i]
		var b: Array = rows[i + 1]
		var core: Vector3 = (a[0] + a[3] + b[0] + b[3]) * 0.25
		for n in 3:
			k.face(PackedVector3Array([a[n], a[n + 1], b[n + 1], b[n]]), core, under if n == 2 else color.darkened(0.12) if n == 0 else color)
	for end: int in [0, -1]:
		var other: Array = rows[1 if end == 0 else -2]
		k.face(PackedVector3Array(rows[end]), (other[0] + other[3]) * 0.5, under)


static func _up(on: Transform3D, p: Vector2, z: float) -> Vector3:
	return on * Vector3(p.x, p.y, z)
