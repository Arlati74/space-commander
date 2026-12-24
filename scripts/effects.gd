class_name Effects
extends Node3D
## Blaster bolts, sparks and explosions, drawn as two batches of small boxes.

const MAX_BOLTS := 1200
const MAX_BITS := 400
const MAX_DUST := 320
const DUSTY := 25.0 ## metres under the hull where the air starts to lift the ground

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
var _dust_mesh: MultiMesh
var _dust: Array[Bit] = []
var _owed := 0.0 ## parts of a puff not yet made


func _init() -> void:
	var box := BoxMesh.new()
	box.size = Vector3.ONE
	_bolts = _batch(box, MAX_BOLTS)
	var shard := PrismMesh.new()
	shard.size = Vector3.ONE
	_bits_mesh = _batch(shard, MAX_BITS)
	_dust_mesh = _batch(MeshKit.globe(1.0, 0, func(_d: Vector3) -> Color: return Color.WHITE), MAX_DUST)


## Everything in flight goes along when the world is moved under the ship.
func shift(by: Vector3) -> void:
	for bit in _bits:
		bit.position += by
	for puff in _dust:
		puff.position += by
	for b in _blasts:
		b.node.position += by


func clear() -> void:
	_bits.clear()
	_dust.clear()
	_dust_mesh.visible_instance_count = 0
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


## Dust, spray or snow torn up behind a ship that flies close to the ground,
## in two trails that stand out to the sides. Called once each physics step.
func kick_up(land: Surface, ship: FlightModel, dt: float) -> void:
	var speed := ship.velocity.length()
	if speed < 80.0:
		return
	var under := land.above_ground(ship.position) - ship.stats.collision_radius
	if under > DUSTY:
		return
	if land is Station: # no dust on bare metal, but static jumps over
		if randf() < dt * 22.0:
			var foot := ship.position + ship.velocity * 0.02
			foot.y = land.ground(foot.x, foot.z).w + 0.6
			sparks(foot, ship.velocity * 0.75, Color(0.55, 0.9, 1.0), 2, 26.0, 0.3, 0.35)
		return
	var strength := (1.0 - maxf(under, 0.0) / DUSTY) * clampf((speed - 80.0) / 220.0, 0.0, 1.0)
	var forward := ship.velocity / speed
	var right := forward.cross(Vector3.UP).normalized()
	_owed += (130.0 + 320.0 * strength) * dt
	var color := _ground_color(land, ship.position)
	while _owed >= 1.0:
		_owed -= 1.0
		if _dust.size() >= MAX_DUST:
			return
		var side := 1.0 if randf() < 0.5 else -1.0
		var at := ship.position + forward * randf_range(-5.0, 4.0) + right * side * randf_range(2.0, 7.0)
		at.y = land.ground(at.x, at.z).w + randf_range(0.0, 1.5)
		var puff := Bit.new()
		puff.position = at
		# Carried along for a moment, so that it can be seen falling behind
		puff.velocity = ship.velocity * randf_range(0.9, 0.98) + right * side * randf_range(6.0, 34.0) + Vector3.UP * randf_range(3.0, 10.0 + 22.0 * strength)
		puff.axis = forward # stretched along the way it goes
		puff.size = (0.25 + 0.45 * strength) * randf_range(0.4, 1.4)
		puff.full_life = randf_range(0.25, 0.55)
		puff.life = puff.full_life
		puff.color = color.lightened(randf_range(0.0, 0.35))
		_dust.append(puff)


## The colour of the river bed down in a canyon, and of the plain up on top.
static func _ground_color(land: Surface, at: Vector3) -> Color:
	var bed := land.in_canyon(at)
	var color: Color
	if land.detailed:
		var pair: Array = land.shape.real["river" if bed else "plain"]
		color = Color(pair[0]).lerp(Color(pair[1]), 0.65)
	else:
		color = Color(land.shape["bed" if bed else "top"])
	# Glowing or dark ground throws up grey ash
	if land.shape.real.has("molten") and bed:
		color = Color("6d6468")
	if land.planet == "frost": # snow
		return color.lerp(Color.WHITE, 0.55)
	return color


func animate(dt: float) -> void:
	_animate_dust(dt)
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


func _animate_dust(dt: float) -> void:
	var kept: Array[Bit] = []
	var drag := exp(-1.2 * dt)
	for puff in _dust:
		puff.life -= dt
		if puff.life > 0.0:
			puff.velocity *= drag
			puff.position += puff.velocity * dt
			kept.append(puff)
	_dust = kept
	_dust_mesh.visible_instance_count = _dust.size()
	for i in _dust.size():
		var puff := _dust[i]
		var age := 1.0 - puff.life / puff.full_life
		# Billows out, then thins away to nothing
		var grown := puff.size * (0.6 + 1.2 * age) * minf((1.0 - age) * 2.0, 1.0)
		var basis := Basis.looking_at(puff.axis).scaled_local(Vector3(grown, grown * 0.7, grown * 2.6))
		_dust_mesh.set_instance_transform(i, Transform3D(basis, puff.position))
		_dust_mesh.set_instance_color(i, puff.color)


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
