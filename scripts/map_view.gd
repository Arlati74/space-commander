class_name MapView
extends Node3D
## What every place has in common: light, the far backdrop and drifting specks.

var environment := Environment.new()
var _far := Node3D.new() ## keeps its distance from the camera
var _dust: ShaderMaterial
var _dust_node: MeshInstance3D


func follow(eye: Vector3, velocity: Vector3) -> void:
	_far.position = eye
	_dust.set_shader_parameter("eye", eye)
	# At least a little length, so that slow specks still cover a pixel.
	_dust.set_shader_parameter("streak", velocity * 0.028 + Vector3(0.0, 0.12, 0.0))


func show_gates(_value: bool) -> void:
	pass


## The solid things are hidden behind the menus.
func show_arena(_value: bool) -> void:
	pass


func highlight_gate(_index: int) -> void:
	pass


func _add_sun(toward: Vector3, light: Color) -> void:
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	environment.tonemap_mode = Environment.TONE_MAPPER_LINEAR
	environment.glow_intensity = 0.55
	environment.glow_bloom = 0.0
	environment.glow_hdr_threshold = 0.95
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)
	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-toward)
	sun.light_color = light
	sun.light_energy = 1.05
	add_child(sun)
	add_child(_far)


static func _material(shader: Shader, values := {}) -> ShaderMaterial:
	var m := ShaderMaterial.new()
	m.shader = shader
	for key: String in values:
		m.set_shader_parameter(key, values[key])
	return m


func _show(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


static func _hull_material(rim: float, tint := Color.WHITE) -> ShaderMaterial:
	return _material(preload("res://shaders/hull.gdshader"), {"rim": rim, "tint": tint})


func _add_dust() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 3
	var points := PackedVector3Array()
	var ends := PackedVector2Array()
	for i in 260:
		var p := Vector3(rng.randf(), rng.randf(), rng.randf()) * 160.0
		points.append_array([p, p])
		ends.append_array([Vector2.ZERO, Vector2.RIGHT])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_TEX_UV] = ends
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_LINES, arrays)
	mesh.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	_dust = _material(preload("res://shaders/dust.gdshader"))
	_dust_node = _show(mesh, _dust, self)
