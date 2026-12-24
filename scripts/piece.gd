class_name Piece
extends RefCounted
## One convex part of a large structure in space, solid and drawn from the same faces.
## Places are in the map's own metres. Thin parts must be at least 4 m thick, or the
## fastest ships could pass through between two steps.

var faces: Array[PackedVector3Array] = []
var normals := PackedVector3Array() ## outward, one for each face
var offsets := PackedFloat32Array() ## how far out along its normal each face lies
var middle := Vector3.ZERO
var reach := 0.0 ## radius around the middle that holds all of it
var paint := Color.WHITE
var lit := false
var glass := false
var natural := false ## earth and plants: no metal plates on it in the realistic style


## From faces whose corners run round the edge, either way.
static func from_faces(sides: Array) -> Piece:
	var p := Piece.new()
	var points := PackedVector3Array()
	for f: PackedVector3Array in sides:
		points.append_array(f)
	for q in points:
		p.middle += q / points.size()
	for q in points:
		p.reach = maxf(p.reach, q.distance_to(p.middle))
	for f: PackedVector3Array in sides:
		var n := Vector3.ZERO # Newell's method copes with repeated corners
		var center := Vector3.ZERO
		for i in f.size():
			n += (f[i] - p.middle).cross(f[(i + 1) % f.size()] - p.middle)
			center += f[i] / f.size()
		if n.length_squared() < 0.000001:
			continue
		n = n.normalized()
		var points_round := f.duplicate()
		if n.dot(center - p.middle) < 0.0:
			n = -n
			points_round.reverse()
		var far := -INF
		for q in points:
			far = maxf(far, n.dot(q))
		p.faces.append(points_round)
		p.normals.append(n)
		p.offsets.append(far)
	return p


## Between two outlines with the same number of corners: beams, plates, tapered hulls.
static func between(one: PackedVector3Array, other: PackedVector3Array) -> Piece:
	var sides := [one, other]
	for i in one.size():
		var j := (i + 1) % one.size()
		sides.append(PackedVector3Array([one[i], one[j], other[j], other[i]]))
	return from_faces(sides)


static func box(at: Vector3, basis: Basis, size: Vector3) -> Piece:
	var h := size * 0.5
	var low := PackedVector3Array()
	var high := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		low.append(at + basis * Vector3(c.x * h.x, -h.y, c.y * h.z))
		high.append(at + basis * Vector3(c.x * h.x, h.y, c.y * h.z))
	return between(low, high)


## A flat shape given thickness: glass panes, armour, torn plating.
static func plate(outline: PackedVector3Array, out: Vector3, thickness: float) -> Piece:
	var under := PackedVector3Array()
	var over := PackedVector3Array()
	for p in outline:
		under.append(p - out * thickness * 0.5)
		over.append(p + out * thickness * 0.5)
	return between(under, over)


## A round bar, cone or disc with `sides` flat sides.
static func drum(a: Vector3, b: Vector3, ra: float, rb: float, sides := 8) -> Piece:
	var way := (b - a).normalized()
	var x := way.cross(Vector3.UP if absf(way.y) < 0.9 else Vector3.RIGHT).normalized()
	var y := way.cross(x)
	var one := PackedVector3Array()
	var other := PackedVector3Array()
	for i in sides:
		var out := x * cos(TAU * i / sides) + y * sin(TAU * i / sides)
		one.append(a + out * maxf(ra, 0.05))
		other.append(b + out * maxf(rb, 0.05))
	return between(one, other)


## A square beam between two points.
static func beam(a: Vector3, b: Vector3, width: float) -> Piece:
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT
	return box((a + b) * 0.5, Basis.looking_at(b - a, up), Vector3(width, width, a.distance_to(b)))


func painted(color: Color, glowing := false) -> Piece:
	paint = color
	lit = glowing
	return self


func as_glass(color: Color) -> Piece:
	paint = color
	glass = true
	return self


## Earth, ice or leaves rather than something built.
func grown() -> Piece:
	natural = true
	return self


## How far a place is from the surface (negative inside), and the way out: (x, y, z, distance).
func gap(p: Vector3) -> Vector4:
	var closest := 0
	var most := -INF
	for i in normals.size():
		var d := normals[i].dot(p) - offsets[i]
		if d > most:
			most = d
			closest = i
	if most <= 0.0:
		var n := normals[closest]
		return Vector4(n.x, n.y, n.z, most)
	# Outside: the nearest point lies on one of the faces that can be seen from there
	var best := INF
	var way := normals[closest]
	for i in normals.size():
		var d := normals[i].dot(p) - offsets[i]
		if d <= 0.0 or d >= best:
			continue
		var to := p - _nearest_on(i, p)
		var far := to.length()
		if far < best:
			best = far
			way = to / far if far > 0.0001 else normals[i]
	return Vector4(way.x, way.y, way.z, best)


func _nearest_on(index: int, p: Vector3) -> Vector3:
	var f := faces[index]
	var n := normals[index]
	var on := p - n * (n.dot(p) - n.dot(f[0]))
	var best := INF
	var nearest := on
	var inside := true
	for i in f.size():
		var a := f[i]
		var b := f[(i + 1) % f.size()]
		if (b - a).cross(on - a).dot(n) >= 0.0:
			continue
		inside = false
		var q := Geometry3D.get_closest_point_to_segment(on, a, b)
		var d := q.distance_squared_to(on)
		if d < best:
			best = d
			nearest = q
	return on if inside else nearest


## Distance along a ray to it, 0 from inside, -1 for a miss. `padding` makes it that much larger.
func ray(from: Vector3, direction: Vector3, padding := 0.0) -> float:
	var enter := 0.0
	var leave := INF
	for i in normals.size():
		var speed := normals[i].dot(direction)
		var out := normals[i].dot(from) - offsets[i] - padding
		if absf(speed) < 0.0000001:
			if out > 0.0:
				return -1.0
		elif speed < 0.0:
			enter = maxf(enter, -out / speed)
		else:
			leave = minf(leave, -out / speed)
		if enter > leave:
			return -1.0
	return enter
