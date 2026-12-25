class_name HoleView
extends Node3D
## Draws one black hole: a black ball, its disc of glowing gas, the light that bends
## around it, and the gravel that spirals in.

const GRAVEL := 900

var well: Arena.Well
var _materials: Array[ShaderMaterial] = []


func _init(hole: Arena.Well) -> void:
	well = hole
	position = well.position
	var ball := SphereMesh.new()
	ball.radius = well.radius
	ball.height = well.radius * 2.0
	ball.radial_segments = 64 if Style.realistic else 24
	ball.rings = 32 if Style.realistic else 12
	var black := StandardMaterial3D.new()
	black.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	black.albedo_color = Color.BLACK
	black.disable_fog = true
	_show(ball, black)

	var shared := {"center": well.position, "radius": well.radius, "axis": well.axis, "tint": well.color}
	var look := shared.duplicate()
	look.facets = not Style.realistic
	if Style.realistic:
		look.noise = Style.texture("noise")
	var disc := _show(_ring(), _material(preload("res://shaders/hole_gas.gdshader"), look))
	disc.basis = Basis(Quaternion(Vector3.UP, well.axis))
	disc.sorting_offset = 2.0
	var shell := SphereMesh.new()
	shell.radius = well.radius * 4.4
	shell.height = shell.radius * 2.0
	shell.radial_segments = 32
	shell.rings = 16
	_show(shell, _material(preload("res://shaders/hole_light.gdshader"), look))

	var stones := MultiMesh.new()
	stones.transform_format = MultiMesh.TRANSFORM_3D
	stones.use_custom_data = true
	stones.mesh = MeshKit.rock(3, 0)
	stones.instance_count = GRAVEL
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	for i in GRAVEL:
		stones.set_instance_transform(i, Transform3D(Basis.IDENTITY, Vector3.ZERO))
		stones.set_instance_custom_data(i, Color(rng.randf(), rng.randf(), clampf(rng.randfn(0.5, 0.17), 0.0, 1.0), rng.randf()))
	var gravel := MultiMeshInstance3D.new()
	gravel.multimesh = stones
	var fall := shared.duplicate()
	fall.textured = Style.realistic
	gravel.material_override = _material(preload("res://shaders/gravel.gdshader"), fall)
	gravel.top_level = true # its places are worked out in the world
	gravel.custom_aabb = AABB(well.position - Vector3.ONE * 900.0, Vector3.ONE * 1800.0)
	gravel.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(gravel)

	var lamp := OmniLight3D.new()
	lamp.light_color = well.color.lerp(Color.WHITE, 0.25)
	lamp.light_energy = 22.0 if Style.realistic else 12.0
	lamp.omni_range = 950.0
	lamp.omni_attenuation = 0.5 # reaches the debris far out
	lamp.light_specular = 0.3
	add_child(lamp)


func show_time(time: float) -> void:
	for material in _materials:
		material.set_shader_parameter("clock", time)


func _show(mesh: Mesh, material: Material) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	return node


func _material(shader: Shader, values: Dictionary) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for key: String in values:
		m.set_shader_parameter(key, values[key])
	_materials.append(m)
	return m


## The flat sheet the gas is drawn on.
func _ring() -> ArrayMesh:
	const SIDES := 72
	const LANES := 6
	var points := PackedVector3Array()
	var corners := PackedInt32Array()
	for lane in LANES + 1:
		for i in SIDES:
			var far := well.radius * lerpf(1.3, 4.05, float(lane) / LANES)
			points.append(Vector3(cos(TAU * i / SIDES), 0, sin(TAU * i / SIDES)) * far)
	for lane in LANES:
		for i in SIDES:
			var a := lane * SIDES + i
			var b := lane * SIDES + (i + 1) % SIDES
			corners.append_array([a, b, a + SIDES, b, b + SIDES, a + SIDES])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh
