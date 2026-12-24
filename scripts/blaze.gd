class_name Blaze
extends MultiMeshInstance3D
## Fire and smoke, as one batch of puffs that cool from white through orange to soot.
## Low poly: faceted balls that shrink away. Realistic: soft clouds that thin out.

const MOST := 1000
const BUSY := 620 ## from here on, trails and dust leave the rest to explosions

class Puff:
	var position: Vector3
	var velocity: Vector3
	var size: float ## metres across when grown
	var grow: float ## share of the size it starts with
	var life: float
	var age := 0.0
	var heat: float ## 1 is white hot, 0 is only smoke or dust
	var cooling: float ## per second
	var drag := 1.5
	var rise := 0.0 ## m/s^2
	var tint: Color ## of what is left when the fire is out
	var dice: float

var _puffs: Array[Puff] = []
var _realistic := false
var _materials := {}


func _init() -> void:
	cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	_dress(false)


func _dress(realistic: bool) -> void:
	_realistic = realistic
	var multi := MultiMesh.new()
	multi.transform_format = MultiMesh.TRANSFORM_3D
	multi.use_colors = true
	multi.use_custom_data = true
	if realistic:
		var quad := QuadMesh.new()
		quad.size = Vector2(2, 2)
		multi.mesh = quad
	else:
		multi.mesh = _lump()
	multi.instance_count = MOST
	multi.visible_instance_count = 0
	multi.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	multimesh = multi
	if not _materials.has(realistic):
		var material := ShaderMaterial.new()
		material.shader = load("res://shaders/real_blaze.gdshader" if realistic else "res://shaders/blaze.gdshader")
		if realistic:
			material.set_shader_parameter("noise", Style.texture("noise"))
		_materials[realistic] = material
	material_override = _materials[realistic]


## A rough ball without a colour of its own.
static func _lump() -> ArrayMesh:
	var arrays := MeshKit.rock(5, 1, 1.0).surface_get_arrays(0)
	arrays[Mesh.ARRAY_COLOR] = null
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


func add(at: Vector3, velocity: Vector3, size: float, life: float, heat: float, tint: Color) -> Puff:
	var puff := Puff.new()
	puff.position = at
	puff.velocity = velocity
	puff.size = size
	puff.grow = 0.35
	puff.life = life
	puff.heat = heat
	puff.cooling = heat / life * 1.6
	puff.tint = tint
	puff.dice = randf()
	if _puffs.size() < MOST:
		_puffs.append(puff)
	return puff


func is_busy() -> bool:
	return _puffs.size() > BUSY


func clear() -> void:
	_puffs.clear()
	multimesh.visible_instance_count = 0


func shift(by: Vector3) -> void:
	for puff in _puffs:
		puff.position += by


func animate(dt: float) -> void:
	if _puffs.is_empty():
		multimesh.visible_instance_count = 0
		return
	if _realistic != Style.realistic:
		_dress(Style.realistic)
	var kept: Array[Puff] = []
	for puff in _puffs:
		puff.age += dt
		if puff.age < puff.life:
			puff.velocity *= exp(-puff.drag * dt)
			puff.velocity.y += puff.rise * dt
			puff.position += puff.velocity * dt
			puff.heat = maxf(puff.heat - puff.cooling * dt, 0.0)
			kept.append(puff)
	_puffs = kept
	var eye := get_viewport().get_camera_3d()
	if _realistic and eye: # see-through things are drawn from the back
		var from := eye.global_position
		var order: Array[Vector2] = []
		for i in _puffs.size():
			order.append(Vector2(-_puffs[i].position.distance_squared_to(from), i))
		order.sort()
		var sorted: Array[Puff] = []
		for o in order:
			sorted.append(_puffs[int(o.y)])
		_puffs = sorted
	multimesh.visible_instance_count = _puffs.size()
	for i in _puffs.size():
		var puff := _puffs[i]
		var t := puff.age / puff.life
		var grown := puff.size * lerpf(puff.grow, 1.0, 1.0 - pow(1.0 - t, 2.5))
		var basis: Basis
		if _realistic:
			basis = Basis.IDENTITY.scaled(Vector3.ONE * grown)
		else:
			grown *= minf((1.0 - t) * 2.2, 1.0)
			var axis := Vector3(puff.dice - 0.5, 0.6, fmod(puff.dice * 7.0, 1.0) - 0.5).normalized()
			basis = Basis(axis, puff.dice * 40.0 + puff.age * (puff.dice - 0.5) * 3.0).scaled(Vector3.ONE * maxf(grown * 0.8, 0.01))
		multimesh.set_instance_transform(i, Transform3D(basis, puff.position))
		multimesh.set_instance_color(i, puff.tint)
		multimesh.set_instance_custom_data(i, Color(puff.heat, t, puff.dice, 0.0))
