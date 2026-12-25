class_name GripView
extends MeshInstance3D
## The arms of the maw that have caught a ship: they reach up out of its mouth and wind around it.

const ARMS := 3
const JOINTS := 22
const COILS := 11 ## of those, wound around the ship
const SIDES := 7

var _mesh := ImmediateMesh.new()


func _init(material: Material) -> void:
	mesh = _mesh
	material_override = material
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	visible = false


func show_grip(perils: Perils, ship: Transform3D, size: float, shift: Vector3) -> void:
	visible = perils.gripped
	if not visible:
		return
	_mesh.clear_surfaces()
	_mesh.surface_begin(Mesh.PRIMITIVE_TRIANGLES)
	var mouth := perils.lair - shift
	var shown := smoothstep(0.0, 0.22, perils.grip) # they shoot out, then hold
	for arm in ARMS:
		var points := PackedVector3Array()
		var widths := PackedFloat32Array()
		var side := Vector3.RIGHT.rotated(Vector3.UP, TAU * arm / ARMS)
		var root := mouth + side * 12.0 - Vector3(0, 6, 0)
		var turn := TAU * arm / ARMS
		var hold := ship * (Vector3(cos(turn), sin(turn), 0.0) * size * 1.5 + Vector3(0, 0, size * (1.4 - arm)))
		for n in JOINTS - COILS:
			var t := float(n) / (JOINTS - COILS)
			var p := root.lerp(hold, t) + (side * 26.0 * sin(perils.grip * 7.0 + arm + t * 4.0) + Vector3.UP * 14.0) * sin(PI * t) * clampf(root.distance_to(hold) / 120.0, 0.0, 1.0)
			points.append(root.lerp(p, shown))
			widths.append(lerpf(6.5, size * 0.42, t))
		for n in COILS:
			var t := n / (COILS - 1.0)
			var a := turn + t * TAU * 1.15 * (1.0 if arm % 2 else -1.0)
			var p := ship * (Vector3(cos(a), sin(a), 0.0) * size * 1.5 + Vector3(0, 0, size * (1.4 - arm - t * 1.1)))
			points.append(root.lerp(p, shown))
			widths.append(size * lerpf(0.42, 0.08, t))
		_tube(points, widths, MineWorks.FLESH if arm % 2 else MineWorks.SKIN)
	_mesh.surface_end()


func _tube(points: PackedVector3Array, widths: PackedFloat32Array, tone: Color) -> void:
	var rings: Array[PackedVector3Array] = []
	for n in points.size():
		var way := (points[mini(n + 1, points.size() - 1)] - points[maxi(n - 1, 0)]).normalized()
		var right := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
		var up := right.cross(way)
		var ring := PackedVector3Array()
		for k in SIDES:
			var a := TAU * k / SIDES
			ring.append(right * cos(a) + up * sin(a))
		rings.append(ring)
	for n in points.size() - 1:
		for k in SIDES:
			var next := (k + 1) % SIDES
			for corner: Vector2i in [Vector2i(n, k), Vector2i(n, next), Vector2i(n + 1, k), Vector2i(n, next), Vector2i(n + 1, next), Vector2i(n + 1, k)]:
				var out := rings[corner.x][corner.y]
				_mesh.surface_set_normal(out)
				_mesh.surface_set_color(Color(tone.darkened(0.12 * (n % 2)), 1.0))
				_mesh.surface_set_uv(Vector2(0.12, 0.4))
				_mesh.surface_add_vertex(points[corner.x] + out * widths[corner.x])
