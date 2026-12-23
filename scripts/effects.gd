class_name Effects
extends Node3D
## Blaster bolts, sparks and explosions, drawn as two batches of small boxes.

const MAX_BOLTS := 1200
const MAX_BITS := 400

class Bit:
	var position: Vector3
	var velocity: Vector3
	var axis: Vector3
	var size: float
	var life: float
	var full_life: float
	var color: Color

var _bolts: MultiMesh
var _bits_mesh: MultiMesh
var _bits: Array[Bit] = []
var _blasts: Array[Dictionary] = []


func _init() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_bolts = _batch(box, MAX_BOLTS)
	var shard := PrismMesh.new()
	shard.size = Vector3.ONE
	_bits_mesh = _batch(shard, MAX_BITS)


## Everything in flight goes along when the world is moved under the ship.
func shift(by: Vector3) -> void:
	for bit in _bits:
		bit.position += by
	for b in _blasts:
		b.node.position += by


func clear() -> void:
	_bits.clear()
	for b in _blasts:
		b.node.queue_free()
	_blasts.clear()
	_bolts.visible_instance_count = 0
	_bits_mesh.visible_instance_count = 0


## `behind` is how long before the current simulation step this frame is.
func draw_bolts(shots: Array[Duel.Shot], behind: float) -> void:
	var count := mini(shots.size(), MAX_BOLTS)
	_bolts.visible_instance_count = count
	for i in count:
		var shot := shots[i]
		var gun: Dictionary = Blaster.ALL[shot.gun]
		var way := shot.velocity.normalized()
		var basis := Basis.looking_at(way, Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT)
		_bolts.set_instance_transform(i, Transform3D(basis.scaled_local(gun.size), shot.position - shot.velocity * behind))
		_bolts.set_instance_color(i, (gun.color as Color).lerp(Color.WHITE, 0.25))


func sparks(at: Vector3, drift: Vector3, color: Color, count: int, speed := 30.0, size := 0.5, life := 0.5) -> void:
	for i in count:
		if _bits.size() >= MAX_BITS:
			return
		var bit := Bit.new()
		bit.position = at
		var way := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		bit.velocity = drift + way * speed * randf_range(0.3, 1.0)
		bit.axis = way.cross(Vector3(0.3, 0.8, 0.5)).normalized()
		bit.size = size * randf_range(0.5, 1.3)
		bit.full_life = life * randf_range(0.5, 1.0)
		bit.life = bit.full_life
		bit.color = color
		_bits.append(bit)


func explode(at: Vector3, drift: Vector3, size: float) -> void:
	sparks(at, drift, Color(0.75, 0.82, 0.90), 60, 55.0, size * 0.28, 2.4)
	sparks(at, drift, Color(1.0, 0.55, 0.15), 70, 80.0, size * 0.18, 1.2)
	for n in 5:
		var node := MeshInstance3D.new()
		node.mesh = MeshKit.globe(1.0, 1, func(_d: Vector3) -> Color: return Color.WHITE)
		var material := StandardMaterial3D.new()
		material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
		node.material_override = material
		node.position = at + (Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * size * 0.45 if n else Vector3.ZERO)
		node.visible = false
		add_child(node)
		_blasts.append({"node": node, "age": -0.09 * n, "size": size * (3.4 if n == 0 else randf_range(1.5, 2.4)), "drift": drift})


func animate(dt: float) -> void:
	var kept: Array[Bit] = []
	for bit in _bits:
		bit.life -= dt
		if bit.life > 0.0:
			bit.position += bit.velocity * dt
			kept.append(bit)
	_bits = kept
	_bits_mesh.visible_instance_count = _bits.size()
	for i in _bits.size():
		var bit := _bits[i]
		var left := bit.life / bit.full_life
		var basis := Basis(bit.axis, bit.life * 9.0).scaled(Vector3.ONE * bit.size * sqrt(left))
		_bits_mesh.set_instance_transform(i, Transform3D(basis, bit.position))
		_bits_mesh.set_instance_color(i, bit.color)
	for b: Dictionary in _blasts.duplicate():
		b.age += dt
		var t: float = b.age / 0.7
		var node: MeshInstance3D = b.node
		node.visible = t > 0.0
		if t >= 1.0:
			node.queue_free()
			_blasts.erase(b)
		elif t > 0.0:
			node.position += b.drift * dt
			node.scale = Vector3.ONE * b.size * (1.0 - pow(1.0 - t, 3.0))
			var c := Color(1.0, 0.97, 0.80).lerp(Color(1.0, 0.42, 0.10), minf(t * 1.8, 1.0))
			node.material_override.albedo_color = Color(c, 1.0 - t * t)


func _batch(mesh: Mesh, count: int) -> MultiMesh:
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.mesh = mesh
	multi.instance_count = count
	multi.visible_instance_count = 0
	multi.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	var node := MultiMeshInstance3D.new()
	node.multimesh = multi
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return multi
