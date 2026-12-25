class_name MeshKit
extends RefCounted
## Builds flat-shaded low-poly meshes from convex parts, in code.

var mirror := false ## also add each part reflected across x = 0
var hole: Array[Plane] = [] ## whatever lies behind all of these is cut away
var silent := false ## parts are left out, but later faces keep their brightness
var shade_variation := 0.05 ## each face gets a slightly different brightness
var keep_parts := false ## also list every part as a solid piece
var parts: Array[Piece] = []
var _vertices := PackedVector3Array()
var _normals := PackedVector3Array()
var _colors := PackedColorArray()
var painter: Callable ## (colour, zone) -> final colour
var glassy := false ## the part being added is glass; marked for the realistic look
var zone := "" ## which part of a ship is being built, for its paint job
var livery: Livery ## shapes painted onto some faces
var _rng := RandomNumberGenerator.new()


## A convex shape given as faces; each face is turned to point away from the middle.
func part(faces: Array, color: Color, lit := false) -> void:
	var middle := Vector3.ZERO
	var count := 0
	for f: PackedVector3Array in faces:
		for p in f:
			middle += p
			count += 1
	middle /= count
	for f: PackedVector3Array in faces:
		face(f, middle, color, lit)


func _keep(faces: Array) -> void:
	parts.append(Piece.from_faces(faces))
	if not mirror:
		return
	var other := []
	for f: PackedVector3Array in faces:
		var flipped := PackedVector3Array()
		for p in f:
			flipped.append(Vector3(-p.x, p.y, p.z))
		other.append(flipped)
	parts.append(Piece.from_faces(other))


## Skins a row of rings that all have the same number of points.
func loft(rings: Array, color: Color, cap_front := true, cap_back := true, lit := false) -> void:
	for r in rings.size() - 1:
		var a: PackedVector3Array = rings[r]
		var b: PackedVector3Array = rings[r + 1]
		var faces := []
		for i in a.size():
			var j := (i + 1) % a.size()
			faces.append(PackedVector3Array([a[i], a[j], b[j], b[i]]))
		if keep_parts:
			_keep(faces + [a, b]) # closed, also where the next one goes on
		if cap_front and r == 0:
			faces.append(a)
		if cap_back and r == rings.size() - 2:
			faces.append(b)
		part(faces, color, lit)


## An eight-point ring (a box with cut corners) facing along z.
static func ring(z: float, x: float, y: float, w: float, h: float, cut := 0.3) -> PackedVector3Array:
	var a := w * 0.5
	var b := h * 0.5
	var c := minf(a, b) * 2.0 * cut
	var out := PackedVector3Array()
	for p: Vector2 in [Vector2(a - c, b), Vector2(a, b - c), Vector2(a, c - b), Vector2(a - c, -b),
			Vector2(c - a, -b), Vector2(-a, c - b), Vector2(-a, b - c), Vector2(c - a, b)]:
		out.append(Vector3(x + p.x, y + p.y, z))
	return out


## A flat panel (wing, fin) from four corners, thickened along `up`.
func slab(corners: PackedVector3Array, up: Vector3, thickness: float, color: Color, lit := false) -> void:
	var top := PackedVector3Array()
	var bottom := PackedVector3Array()
	for c in corners:
		top.append(c + up * thickness * 0.5)
		bottom.append(c - up * thickness * 0.5)
	loft([top, bottom], color, true, true, lit)


func box(at: Transform3D, size: Vector3, color: Color, lit := false) -> void:
	var h := size * 0.5
	var corners := PackedVector3Array()
	for c: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		corners.append(at * Vector3(c.x * h.x, 0, c.y * h.z))
	slab(corners, at.basis.y.normalized(), size.y, color, lit)


## A straight beam between two points.
func beam(a: Vector3, b: Vector3, width: float, color: Color, lit := false) -> void:
	var up := Vector3.UP if absf((b - a).normalized().y) < 0.95 else Vector3.RIGHT
	box(Transform3D(Basis.looking_at(b - a, up), (a + b) * 0.5), Vector3(width, width, a.distance_to(b)), color, lit)


func commit() -> ArrayMesh:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = _vertices
	arrays[Mesh.ARRAY_NORMAL] = _normals
	arrays[Mesh.ARRAY_COLOR] = _colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## The corners of an icosphere of radius 1, three per triangle.
static func ico(subdivisions: int) -> PackedVector3Array:
	var t := (1.0 + sqrt(5.0)) / 2.0
	var v: Array[Vector3] = []
	for p: Vector3 in [Vector3(-1, t, 0), Vector3(1, t, 0), Vector3(-1, -t, 0), Vector3(1, -t, 0),
			Vector3(0, -1, t), Vector3(0, 1, t), Vector3(0, -1, -t), Vector3(0, 1, -t),
			Vector3(t, 0, -1), Vector3(t, 0, 1), Vector3(-t, 0, -1), Vector3(-t, 0, 1)]:
		v.append(p.normalized())
	var tris := [0,11,5, 0,5,1, 0,1,7, 0,7,10, 0,10,11, 1,5,9, 5,11,4, 11,10,2, 10,7,6, 7,1,8,
		3,9,4, 3,4,2, 3,2,6, 3,6,8, 3,8,9, 4,9,5, 2,4,11, 6,2,10, 8,6,7, 9,8,1]
	var list := PackedVector3Array()
	for i: int in tris:
		list.append(v[i])
	for pass_index in subdivisions:
		var finer := PackedVector3Array()
		for i in range(0, list.size(), 3):
			var a := list[i]; var b := list[i + 1]; var c := list[i + 2]
			var ab := (a + b).normalized(); var bc := (b + c).normalized(); var ca := (c + a).normalized()
			finer.append_array([a, ab, ca, ab, b, bc, ca, bc, c, ab, bc, ca])
		list = finer
	return list


## An icosphere pushed in and out by noise, radius about 1.
static func rock(noise_seed: int, detail := 2, roughness := 1.0) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = 0.9
	var list := ico(detail)
	var kit := MeshKit.new()
	for i in range(0, list.size(), 3):
		var face := PackedVector3Array()
		var height := 0.0
		for k in 3:
			var n := noise.get_noise_3dv(list[i + k])
			height += n / 3.0
			face.append(list[i + k] * (1.0 + clampf(n * 0.35, -0.16, 0.1) * roughness))
		var ice := Color(0.80, 0.90, 0.97) if height > 0.12 else Color(0.47, 0.55, 0.66)
		kit.face(face, Vector3.ZERO, ice if height > -0.18 else Color(0.33, 0.36, 0.46))
	return kit.commit()


## Like `rock`, but rounded and finer, for the realistic style.
static func smooth_rock(noise_seed: int, detail := 4, roughness := 1.0) -> ArrayMesh:
	var noise := FastNoiseLite.new()
	noise.seed = noise_seed
	noise.frequency = 0.9
	var small := FastNoiseLite.new()
	small.seed = noise_seed + 1
	small.frequency = 2.6
	small.fractal_type = FastNoiseLite.FRACTAL_RIDGED
	small.fractal_octaves = 3
	var shape := func(d: Vector3) -> Vector3:
		return d * (1.0 + clampf(noise.get_noise_3dv(d) * 0.35, -0.16, 0.1) * roughness + small.get_noise_3dv(d) * 0.035 * roughness)
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()
	var list := ico(detail)
	list.reverse() # Godot draws clockwise faces
	for d in list:
		var p: Vector3 = shape.call(d)
		var side := d.cross(Vector3.UP if absf(d.y) < 0.9 else Vector3.RIGHT).normalized()
		var up := side.cross(d)
		var a: Vector3 = shape.call((d + side * 0.03).normalized())
		var b: Vector3 = shape.call((d + up * 0.03).normalized())
		var n := (a - p).cross(b - p).normalized()
		points.append(p)
		normals.append(n if n.dot(d) > 0.0 else -n)
		var icy := smoothstep(0.02, 0.24, noise.get_noise_3dv(d))
		colors.append(Color(0.40, 0.46, 0.55).lerp(Color(0.80, 0.90, 0.97), icy))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_COLOR] = colors
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## A ball of flat faces coloured by a function of direction.
static func globe(radius: float, subdivisions: int, paint: Callable) -> ArrayMesh:
	var kit := MeshKit.new()
	kit.shade_variation = 0.03
	var list := ico(subdivisions)
	for i in range(0, list.size(), 3):
		var middle := (list[i] + list[i + 1] + list[i + 2]).normalized()
		kit.face(PackedVector3Array([list[i] * radius, list[i + 1] * radius, list[i + 2] * radius]), Vector3.ZERO, paint.call(middle))
	return kit.commit()


## One flat face, turned to point away from `middle`.
func face(f: PackedVector3Array, middle: Vector3, color: Color, lit := false) -> void:
	var n := Vector3.ZERO # Newell's method copes with repeated corners
	var center := Vector3.ZERO
	for i in f.size():
		n += f[i].cross(f[(i + 1) % f.size()])
		center += f[i] / f.size()
	if n.length_squared() < 1e-12:
		return
	n = n.normalized()
	var points := f.duplicate()
	if n.dot(center - middle) < 0.0:
		n = -n
	else:
		points.reverse() # Godot draws clockwise faces
	_emit(points, n, color, lit)
	if mirror:
		var other := PackedVector3Array()
		for p in points:
			other.append(Vector3(-p.x, p.y, p.z))
		other.reverse()
		_emit(other, Vector3(-n.x, n.y, n.z), color, lit)


func _emit(p: PackedVector3Array, n: Vector3, color: Color, lit: bool) -> void:
	var bright := _brightness()
	glassy = color.r * 3.0 <= color.b and color.b < 0.6 # whatever it is painted
	var paint: Color = painter.call(color, zone) if painter.is_valid() else color
	var marks: Array[Livery.Mark] = []
	if livery and not silent:
		marks = livery.over(color, zone, n)
	for i in range(1, p.size() - 1):
		if marks.is_empty():
			_triangle(p[0], p[i], p[i + 1], n, paint, lit, bright)
			continue
		for piece: Array in Livery.cut(PackedVector3Array([p[0], p[i], p[i + 1]]), marks, paint):
			var shape: PackedVector3Array = piece[0]
			for k in range(1, shape.size() - 1):
				_triangle(shape[0], shape[k], shape[k + 1], n, piece[1], lit or piece[2], bright)


func _brightness() -> float:
	return 1.0 + (_rng.randf() - 0.5) * 2.0 * shade_variation


func _triangle(a: Vector3, b: Vector3, c: Vector3, n: Vector3, color: Color, lit: bool, bright: float) -> void:
	if silent:
		return
	var paint := Color(color.r * bright, color.g * bright, color.b * bright, _mark(color, lit))
	if hole:
		_cut_hole(PackedVector3Array([a, b, c]), n, paint)
		return
	for q: Vector3 in [a, b, c]:
		_vertices.append(q)
		_normals.append(n)
		_colors.append(paint)


## What the hull shaders read from a vertex's alpha.
func _mark(color: Color, lit: bool) -> float:
	if lit:
		return Skins.LIVE_LIGHT if is_equal_approx(color.a, Skins.LIVE_LIGHT) else 0.0
	return 0.8 if glassy else Skins.LIVE_PAINT if is_equal_approx(color.a, Skins.LIVE_PAINT) else 1.0


## Keeps the parts of a flat shape that are in front of any of the hole's planes.
func _cut_hole(rest: PackedVector3Array, n: Vector3, paint: Color) -> void:
	var kept: Array[PackedVector3Array] = []
	for plane in hole:
		var front := PackedVector3Array()
		var behind := PackedVector3Array()
		for i in rest.size():
			var p := rest[i]
			var q := rest[(i + 1) % rest.size()]
			var dp := plane.distance_to(p)
			var dq := plane.distance_to(q)
			if dp >= 0.0:
				front.append(p)
			if dp <= 0.0:
				behind.append(p)
			if dp * dq < 0.0:
				var m := p.lerp(q, dp / (dp - dq))
				front.append(m)
				behind.append(m)
		if front.size() > 2:
			kept.append(front)
		rest = behind
		if rest.size() < 3:
			break
	for shape in kept:
		for i in range(1, shape.size() - 1):
			for q: Vector3 in [shape[0], shape[i], shape[i + 1]]:
				_vertices.append(q)
				_normals.append(n)
				_colors.append(paint)
