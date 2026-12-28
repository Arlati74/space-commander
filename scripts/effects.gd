class_name Effects
extends Node3D
## Blaster bolts, sparks, explosions and the wrecks they leave. Most of it is drawn in a few batches.

const MAX_BOLTS := 1200
const MAX_BITS := 700
const MAX_DUST := 320
const MAX_WRECKS := 6 ## beyond this the oldest go early, once nobody can be watching them any more
const MAX_MARKS := 24
const DUSTY := 25.0 ## metres under the hull where the air starts to lift the ground

class Bit:
	var position: Vector3
	var velocity: Vector3
	var axis: Vector3
	var size: float
	var life: float
	var full_life: float
	var color: Color
	var streak := 0.0 ## stretched along its way, metres per m/s; 0 for a shard
	var pull := 0.0 ## m/s^2 downwards

var blaze := Blaze.new()
var _wrecks: Array[Wreck] = []
var _bolts: MultiMesh
var _bits_mesh: MultiMesh
var _bits: Array[Bit] = []
var _rings: Array[Dictionary] = []
var _flashes: Array[Dictionary] = []
var _marks: Array[MeshInstance3D] = [] ## burnt ground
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
	add_child(blaze)


## Everything in flight goes along when the world is moved under the ship.
func shift(by: Vector3) -> void:
	for left in _wrecks:
		left.shift(by)
	for bit in _bits:
		bit.position += by
	for puff in _dust:
		puff.position += by
	blaze.shift(by)
	for thing in _rings + _flashes:
		thing.node.position += by
	for mark in _marks:
		mark.position += by


func clear() -> void:
	_bits.clear()
	_dust.clear()
	_dust_mesh.visible_instance_count = 0
	blaze.clear()
	for thing in _rings + _flashes:
		thing.node.queue_free()
	_rings.clear()
	_flashes.clear()
	for node: Node3D in _wrecks + _marks:
		node.queue_free()
	_wrecks.clear()
	_marks.clear()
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
		_bit(at, drift, color, speed, size, life)


func _bit(at: Vector3, drift: Vector3, color: Color, speed: float, size: float, life: float) -> Bit:
	if _bits.size() >= MAX_BITS:
		return null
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
	return bit


## A ship is destroyed: it blows up and its pieces fly on. `clatter` plays their
## sounds: (id, place, pitch).
func wreck(ship: Fighter, skin: Dictionary, arena: Arena, clatter: Callable) -> Wreck:
	var land := arena as Surface
	var flight := ship.flight
	blast(flight.position, flight.velocity * 0.4, ship.stats.collision_radius, land)
	var left := Wreck.new(ship, skin, arena, self, clatter)
	add_child(left)
	_wrecks.append(left)
	if land:
		_scorch(land, flight.position, ship.stats.collision_radius)
	return left


## A ball of fire that turns to smoke, with a flash, a shock wave and sparks.
func blast(at: Vector3, drift: Vector3, size: float, land: Surface = null) -> void:
	_flash(at, size)
	_ring(at, size * 7.5, land)
	sparks(at, drift, Color(0.26, 0.27, 0.30), 40, 55.0, size * 0.16, 2.2)
	for n in 60: # burning drops that draw lines
		var bit := _bit(at, drift, Color(1.0, 0.62, 0.22).lerp(Color(1.0, 0.92, 0.6), randf()), 120.0, size * 0.035, 1.5)
		if bit:
			bit.streak = 0.055
			bit.pull = 40.0 if land else 0.0
	# Facets look best as many small lumps, soft clouds as fewer large ones.
	var lump := size * (1.0 if Style.realistic else 0.66)
	var count := 34 if Style.realistic else 64
	for n in count:
		var way := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)).normalized()
		if land:
			way.y = absf(way.y) * 0.9 + 0.1
		var core := n < count / 3
		var speed := randf_range(1.0, 3.0) if core else randf_range(3.5, 8.5)
		var puff := blaze.add(at + way * size * randf_range(0.1, 0.6), drift * randf_range(0.3, 0.9) + way * size * speed,
			lump * (randf_range(1.2, 1.9) if core else randf_range(0.7, 1.35)), randf_range(1.2, 2.2) if core else randf_range(1.5, 3.4),
			randf_range(0.85, 1.0), _soot())
		puff.drag = 2.6
		puff.rise = 9.0 if land else 0.0
	if land: # dust runs out along the ground
		var low := at.y - land.ground_below(at).w < size * 3.0
		for n in 30 if low else 0:
			var way := Vector3.RIGHT.rotated(Vector3.UP, TAU * (n + randf()) / 30.0)
			var foot := at + way * size * 0.8
			foot.y = land.ground_below(foot).w + size * 0.2
			var puff := blaze.add(foot, way * size * randf_range(6.0, 11.0) + Vector3.UP * randf_range(1.0, 7.0), lump * randf_range(0.5, 1.0), randf_range(1.2, 2.4), 0.0, _ground_color(land, foot).lightened(randf_range(0.0, 0.2)))
			puff.drag = 2.4


static func _soot() -> Color:
	return Color(0.27, 0.25, 0.245).lerp(Color(0.48, 0.45, 0.44), randf())


## Fire and then smoke behind something that burns while it moves.
func trail(at: Vector3, velocity: Vector3, strength: float, air: bool) -> void:
	if blaze.is_busy():
		return
	var aside := Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * strength
	var puff := blaze.add(at + aside * 0.25, velocity * randf_range(0.1, 0.3) + aside * 1.2, clampf(strength * (1.5 if Style.realistic else 1.15), 0.7, 4.0) * randf_range(0.6, 1.2), randf_range(0.7, 1.8), randf_range(0.6, 0.9), _soot())
	# Off something that lies still it climbs in a column
	puff.rise = (7.0 if velocity.length() > 12.0 else 22.0) if air else 0.0
	puff.cooling *= 1.5


## Earth thrown up where something comes down.
func throw_dust(land: Surface, at: Vector3, velocity: Vector3, count: int, size: float) -> void:
	if blaze.is_busy():
		return
	for n in count:
		var way := Vector3(randfn(0, 1), absf(randfn(0, 1)) + 0.4, randfn(0, 1)) * size * 2.4
		blaze.add(at, velocity + way, size * randf_range(0.6, 1.4), randf_range(0.6, 1.4), 0.0, _ground_color(land, at).lightened(randf_range(0.0, 0.2)))


func _flash(at: Vector3, size: float) -> void:
	var glare := MeshInstance3D.new()
	var square := QuadMesh.new()
	square.size = Vector2(2, 2)
	glare.mesh = square
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/glare.gdshader")
	glare.material_override = material
	glare.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
	glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	glare.position = at
	var lamp := OmniLight3D.new()
	lamp.light_color = Color(1.0, 0.62, 0.28)
	lamp.omni_range = size * 16.0
	glare.add_child(lamp)
	add_child(glare)
	_flashes.append({"node": glare, "lamp": lamp, "age": 0.0, "size": size})


func _ring(at: Vector3, reach: float, land: Surface) -> void:
	var node := MeshInstance3D.new()
	var square := PlaneMesh.new()
	square.size = Vector2(2, 2)
	node.mesh = square
	var material := ShaderMaterial.new()
	material.shader = preload("res://shaders/shockwave.gdshader")
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	node.position = at
	if land == null:
		node.basis = Basis(Vector3(randfn(0, 1), 0.2, randfn(0, 1)).normalized(), randf_range(0.2, 1.0))
	node.visible = false
	add_child(node)
	_rings.append({"node": node, "age": 0.0, "reach": reach})


## Burnt ground, laid over the land where the ship went in.
func _scorch(land: Surface, at: Vector3, size: float) -> void:
	if land.above_ground(at) > size * 2.0 or land is Atlantis and land.in_canyon(at) or land is Cretaceous and land.over_water(at): # water and glass do not burn
		return
	const STEPS := 14
	var reach := size * 3.4
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var corners := PackedVector3Array()
	for z in STEPS + 1:
		for x in STEPS + 1:
			var p := Vector3(x, 0, z) / STEPS * 2.0 - Vector3(1, 0, 1)
			var ragged := 0.82 + 0.18 * sin(atan2(p.z, p.x) * 7.0 + at.x)
			kit.set_color(Color(0.035, 0.03, 0.03, 0.85 * (1.0 - smoothstep(0.35, ragged, p.length()))))
			var spot := p * reach
			spot.y = land.ground(at.x + spot.x, at.z + spot.z).w - at.y + 0.35
			corners.append(spot)
			kit.add_vertex(spot)
	for z in STEPS:
		for x in STEPS:
			var a := z * (STEPS + 1) + x
			for i: int in [a, a + 1, a + STEPS + 1, a + 1, a + STEPS + 2, a + STEPS + 1]:
				kit.add_index(i)
	var mark := MeshInstance3D.new()
	mark.mesh = kit.commit()
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.transparency = BaseMaterial3D.TRANSPARENCY_ALPHA
	material.vertex_color_use_as_albedo = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.render_priority = -1 # under the smoke
	mark.material_override = material
	mark.position = at
	add_child(mark)
	_marks.append(mark)
	if _marks.size() > MAX_MARKS:
		_marks.pop_front().queue_free()


## Dust, spray or snow torn up behind a ship that flies close to the ground,
## in two trails that stand out to the sides. Called once each physics step.
func kick_up(land: Surface, ship: FlightModel, dt: float) -> void:
	var speed := ship.velocity.length()
	if speed < 80.0:
		return
	var under := land.above_ground(ship.position) - ship.extent(Vector3.DOWN)
	if under > DUSTY:
		return
	if land.in_tunnel(ship.position):
		return
	if land is Station and not land is Atlantis: # no dust on bare metal, but static jumps over
		if randf() < dt * 22.0:
			var foot := ship.position + ship.velocity * 0.02
			foot.y = land.ground_below(foot).w + 0.6
			sparks(foot, ship.velocity * 0.75, Color(0.55, 0.9, 1.0), 2, 26.0, 0.3, 0.35)
		return
	var strength := (1.0 - maxf(under, 0.0) / DUSTY) * clampf((speed - 80.0) / 220.0, 0.0, 1.0)
	var forward := ship.velocity / speed
	var right := forward.cross(Vector3.UP).normalized()
	_owed += (130.0 + 320.0 * strength) * dt
	var color := _ground_color(land, ship.position)
	if land is Cretaceous and land.over_water(ship.position):
		color = Color("cfeeea")
	while _owed >= 1.0:
		_owed -= 1.0
		if _dust.size() >= MAX_DUST:
			return
		var side := 1.0 if randf() < 0.5 else -1.0
		var at := ship.position + forward * randf_range(-5.0, 4.0) + right * side * randf_range(2.0, 7.0)
		at.y = land.ground_below(at).w + randf_range(0.0, 1.5)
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


## Some matches last many minutes without a new round, so wrecks must not pile up.
func _animate_wrecks(dt: float) -> void:
	for n in _wrecks.size() - MAX_WRECKS:
		_wrecks[n].leave_early()
	for left in _wrecks:
		left.animate(dt)
	while _wrecks and _wrecks[0].age >= Wreck.LASTS:
		_wrecks.pop_front().queue_free()


func animate(dt: float) -> void:
	_animate_dust(dt)
	_animate_wrecks(dt)
	blaze.animate(dt)
	var kept: Array[Bit] = []
	for bit in _bits:
		bit.life -= dt
		if bit.life > 0.0:
			bit.velocity.y -= bit.pull * dt
			bit.position += bit.velocity * dt
			kept.append(bit)
	_bits = kept
	_bits_mesh.visible_instance_count = _bits.size()
	for i in _bits.size():
		var bit := _bits[i]
		var left := bit.life / bit.full_life
		var basis := Basis(bit.axis, bit.life * 9.0).scaled(Vector3.ONE * bit.size * sqrt(left))
		if bit.streak > 0.0 and bit.velocity.length_squared() > 1.0:
			var long := bit.velocity.length() * bit.streak
			var up := Vector3.UP if absf(bit.velocity.normalized().y) < 0.95 else Vector3.RIGHT
			basis = Basis.looking_at(bit.velocity, up).scaled_local(Vector3(bit.size, bit.size, maxf(long, bit.size)) * sqrt(left))
		_bits_mesh.set_instance_transform(i, Transform3D(basis, bit.position))
		_bits_mesh.set_instance_color(i, bit.color)
	for f: Dictionary in _flashes.duplicate():
		f.age += dt
		var t: float = f.age / 0.6
		if t >= 1.0:
			f.node.queue_free()
			_flashes.erase(f)
			continue
		f.node.scale = Vector3.ONE * f.size * lerpf(4.0, 6.0, sqrt(t))
		f.node.material_override.set_shader_parameter("strength", pow(1.0 - t, 3.5)) # gone before the lamp
		f.lamp.light_energy = 9.0 * (1.0 - t) * (1.0 - t)
	for r: Dictionary in _rings.duplicate():
		r.age += dt
		var t: float = r.age / 0.75
		if t >= 1.0:
			r.node.queue_free()
			_rings.erase(r)
			continue
		r.node.visible = true
		r.node.scale = Vector3.ONE * maxf(r.reach * (1.0 - pow(1.0 - t, 2.4)), 0.1)
		r.node.material_override.set_shader_parameter("age", t)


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
