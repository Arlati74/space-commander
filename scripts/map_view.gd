class_name MapView
extends Node3D
## What every place has in common: light, the far backdrop and drifting specks.

var environment := Environment.new()
var _far := Node3D.new() ## keeps its distance from the camera
var _sun_lamp: DirectionalLight3D
var _dust: ShaderMaterial
var _dome: ShaderMaterial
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


func show_time(_time: float) -> void:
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
	_sun_lamp = sun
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


## A sky dome writes no depth, so it is sorted with the see-through things, and as the
## nearest of them: its middle is at the camera. Drawn first, it can't cover their glow.
func _show_sky(dome: Mesh, material: Material) -> void:
	material.render_priority = Material.RENDER_PRIORITY_MIN
	_dome = material as ShaderMaterial
	_show(dome, material, _far)


## What shiny things mirror, in the realistic style.
func _reflect(air: Material) -> void:
	var sky := Sky.new()
	sky.sky_material = air
	sky.radiance_size = Sky.RADIANCE_SIZE_128
	environment.sky = sky


## The realistic style's camera and lamp: gentler highlights, and shadows close by.
func _soften(sun: float, shadows: float) -> void:
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 3.0
	environment.glow_hdr_threshold = 1.1
	_sun_lamp.light_energy = sun
	_sun_lamp.shadow_enabled = true
	_sun_lamp.directional_shadow_mode = DirectionalLight3D.SHADOW_ORTHOGONAL
	_sun_lamp.directional_shadow_max_distance = shadows
	_sun_lamp.shadow_blur = 1.5


func _add_stars() -> void:
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in 1500:
		var at := Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized()
		var tint: Color = [Color(0.75, 0.88, 1.0), Color(1.0, 0.85, 0.65), Color(0.9, 0.95, 1.0)][rng.randi() % 3]
		var light := pow(rng.randf(), 3.0)
		var side := at.cross(Vector3.UP if absf(at.y) < 0.9 else Vector3.RIGHT).normalized() * lerpf(7.0, 17.0, light)
		var up := at.cross(side)
		st.set_color(tint * lerpf(0.25, 1.0, light))
		for corner: Vector3 in [side, up, -side, side, -side, -up]: # a small diamond
			st.add_vertex(at * 9000.0 + corner)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_fog = true
	_show(st.commit(), material, _far)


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
