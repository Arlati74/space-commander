class_name SpaceView
extends Node3D
## Everything seen outside the ship: light, sky, rocks, station and gates.

const SUN := Vector3(0.55, 0.42, 0.72)
const NEXT_TINT := Color(1.0, 0.55, 0.12)
const IDLE_TINT := Color(0.05, 0.28, 0.34)

var _far := Node3D.new() ## keeps its distance from the camera
var _dust: ShaderMaterial
var _gate_materials: Array[ShaderMaterial] = []


func _init(arena: Arena) -> void:
	_add_sky()
	_add_dust()
	_add_rocks(arena)
	_add_station(arena)
	_add_gates(arena)


func follow(eye: Vector3, velocity: Vector3) -> void:
	_far.position = eye
	_dust.set_shader_parameter("eye", eye)
	# At least a little length, so that slow specks still cover a pixel.
	_dust.set_shader_parameter("streak", velocity * 0.028 + Vector3(0.0, 0.12, 0.0))


func highlight_gate(index: int) -> void:
	for g in _gate_materials.size():
		_gate_materials[g].set_shader_parameter("tint", NEXT_TINT if g == index else IDLE_TINT)
		_gate_materials[g].set_shader_parameter("pulse", 1.0 if g == index else 0.0)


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


func _add_sky() -> void:
	var sky_material := PanoramaSkyMaterial.new()
	sky_material.panorama = preload("res://art/nebula.png")
	sky_material.filter = false
	var sky := Sky.new()
	sky.sky_material = sky_material
	sky.radiance_size = Sky.RADIANCE_SIZE_32
	var environment := Environment.new()
	environment.background_mode = Environment.BG_SKY
	environment.sky = sky
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.36, 0.47, 0.72)
	environment.ambient_light_energy = 0.55
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_DISABLED
	var world := WorldEnvironment.new()
	world.environment = environment
	add_child(world)

	var sun := DirectionalLight3D.new()
	sun.basis = Basis.looking_at(-SUN)
	sun.light_color = Color(1.0, 0.95, 0.86)
	sun.light_energy = 1.25
	add_child(sun)

	add_child(_far)
	var rng := RandomNumberGenerator.new()
	rng.seed = 11
	var points := PackedVector3Array()
	var colors := PackedColorArray()
	for i in 1700:
		points.append(Vector3(rng.randfn(), rng.randfn(), rng.randfn()).normalized() * 9000.0)
		var tint: Color = [Color(0.75, 0.88, 1.0), Color(1.0, 0.85, 0.65), Color(0.9, 0.95, 1.0)][rng.randi() % 3]
		colors.append(tint * lerpf(0.22, 1.0, pow(rng.randf(), 2.5)))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var stars := ArrayMesh.new()
	stars.add_surface_from_arrays(Mesh.PRIMITIVE_POINTS, arrays)
	var star_material := StandardMaterial3D.new()
	star_material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	star_material.vertex_color_use_as_albedo = true
	star_material.use_point_size = true
	star_material.point_size = 1.0
	_show(stars, star_material, _far)

	var disc := SphereMesh.new()
	disc.radius = 90.0
	disc.height = 180.0
	disc.radial_segments = 16
	disc.rings = 8
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.albedo_color = Color(1.0, 0.97, 0.85)
	_show(disc, glare, _far).position = SUN.normalized() * 8000.0

	var globe := SphereMesh.new()
	globe.radius = 1750.0
	globe.height = 3500.0
	globe.radial_segments = 48
	globe.rings = 24
	var planet := _show(globe, _material(preload("res://shaders/planet.gdshader"),
		{"surface": preload("res://art/planet.png"), "sun": SUN.normalized()}), _far)
	planet.position = Vector3(-3300, -900, -6000)
	planet.rotation = Vector3(0.35, 0.8, 0.3)
	var rings := SurfaceTool.new()
	rings.begin(Mesh.PRIMITIVE_TRIANGLE_STRIP)
	for i in 97:
		var a := TAU * i / 96
		rings.set_uv(Vector2(0, 0)); rings.add_vertex(Vector3(cos(a), 0, sin(a)) * 2200.0)
		rings.set_uv(Vector2(1, 0)); rings.add_vertex(Vector3(cos(a), 0, sin(a)) * 3300.0)
	var ring := _show(rings.commit(), _material(preload("res://shaders/ring.gdshader")), _far)
	ring.position = planet.position
	ring.rotation = Vector3(0.42, 0.0, 0.38)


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
	_show(mesh, _dust, self)


func _add_rocks(arena: Arena) -> void:
	var material := _material(preload("res://shaders/hull.gdshader"),
		{"detail": preload("res://art/rock.png"), "steps": 4.0, "rim": 0.5})
	for variant in 5:
		var group := arena.rocks.filter(func(r: Arena.Rock) -> bool: return r.variant == variant)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.mesh = MeshKit.rock(variant * 7 + 1)
		multi.instance_count = group.size()
		for i in group.size():
			multi.set_instance_transform(i, Transform3D(group[i].basis.scaled(Vector3.ONE * group[i].radius), group[i].position))
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material
		add_child(node)


func _add_station(arena: Arena) -> void:
	var kit := MeshKit.new()
	kit.tile = 48.0
	for b in arena.blocks:
		var paint: Color = [Color(0.50, 0.57, 0.66), Color(0.78, 0.42, 0.18), Color(1.0, 0.70, 0.30)][b.kind]
		kit.box(b.transform, b.half * 2.0, paint, b.kind == 2)
	_show(kit.commit(), _material(preload("res://shaders/hull.gdshader"),
		{"detail": preload("res://art/panel.png"), "rim": 0.5}), self)


func _add_gates(arena: Arena) -> void:
	var kit := MeshKit.new()
	var sides := 12
	for i in sides:
		if i % 3 == 0:
			continue # leave gaps, so that it reads as a hologram
		var a := Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0) * Arena.GATE_RADIUS
		var b := Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0) * Arena.GATE_RADIUS
		kit.beam(a, b, 1.8, Color.WHITE)
	var mesh := kit.commit()
	for g in arena.gates:
		var material := _material(preload("res://shaders/gate.gdshader"), {"tint": IDLE_TINT})
		_gate_materials.append(material)
		_show(mesh, material, self).transform = g
