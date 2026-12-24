class_name SpaceView
extends MapView
## Everything seen outside the ship: light, sky, rocks, station and gates.

const GATE_TINTS: Array[Color] = [Color(1.0, 0.55, 0.12), Color(0.16, 0.62, 0.78), Color(0.10, 0.36, 0.50)] ## next, second, third

var _gate_materials: Array[ShaderMaterial] = []
var _gate_nodes: Array[MeshInstance3D] = []
var _gate_tints: Array[Color] = []
var _next_gate := 0
var _gates := Node3D.new()
var _solids := Node3D.new()
var _sky: Dictionary ## colours from Maps


func _init(arena: Arena) -> void:
	_sky = Maps.ALL[arena.map].sky
	add_child(_gates)
	add_child(_solids)
	_add_sky()
	_add_dust()
	_add_rocks(arena)
	_add_station(arena)
	_add_pieces(arena)
	_add_beacons(arena)
	_add_gates(arena)


func show_gates(value: bool) -> void:
	_gates.visible = value


## Rocks and station are hidden behind the menus.
func show_arena(value: bool) -> void:
	_solids.visible = value
	_dust_node.visible = value


## Shows the next three gates, brightest first. They fade in rather than pop.
func highlight_gate(index: int) -> void:
	_next_gate = index


func _process(dt: float) -> void:
	if not _gates.visible:
		return
	for g in _gate_materials.size():
		var place := posmod(g - _next_gate, _gate_materials.size())
		var wanted := GATE_TINTS[place] if place < GATE_TINTS.size() else Color.BLACK
		_gate_tints[g] = _gate_tints[g].lerp(wanted, 1.0 - exp(-5.0 * dt))
		_gate_nodes[g].visible = _gate_tints[g].get_luminance() > 0.01
		_gate_materials[g].set_shader_parameter("tint", _gate_tints[g])
		_gate_materials[g].set_shader_parameter("pulse", 1.0 if place == 0 else 0.0)


func _add_sky() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = (_sky.base as Color) * 0.45
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.63, 0.80)
	environment.ambient_light_energy = 0.42
	_add_sun(_sky.sun, _sky.light)
	if Style.realistic:
		_add_real_sky()
		return
	_add_nebula()
	_add_stars()

	var disc := SphereMesh.new()
	disc.radius = 110.0
	disc.height = 220.0
	disc.radial_segments = 24
	disc.rings = 12
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.albedo_color = (_sky.light as Color).lerp(Color.WHITE, 0.4)
	_show(disc, glare, _far).position = _sky.sun.normalized() * 8000.0
	_add_planet()


func _add_real_sky() -> void:
	var air := ProceduralSkyMaterial.new()
	air.sky_top_color = (_sky.cloud[0] as Color) * 0.35
	air.sky_horizon_color = (_sky.cloud[1] as Color) * 0.5
	air.ground_horizon_color = air.sky_horizon_color
	air.ground_bottom_color = _sky.base
	_reflect(air)
	environment.ambient_light_energy = 0.62 * _sky.get("fill", 1.0)
	_soften(2.0, 260.0)
	var noise := Style.texture("noise")
	var dome := SphereMesh.new()
	dome.radius = 10500.0
	dome.height = 21000.0
	dome.radial_segments = 48
	_show(dome, _material(load("res://shaders/real_space_sky.gdshader"), {"base": _sky.base, "cloud_a": _sky.cloud[0], "cloud_b": _sky.cloud[1], "sun_light": _sky.light,
		"sun": _sky.sun.normalized(), "thick": _sky.thick, "offset": _sky.seed * 0.137, "noise": noise}), _far)
	var disc := SphereMesh.new()
	disc.radius = 95.0
	disc.height = 190.0
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.albedo_color = (_sky.light as Color).lerp(Color.WHITE, 0.6) * 4.0
	_show(disc, glare, _far).position = _sky.sun.normalized() * 8000.0
	var ball := SphereMesh.new()
	ball.radius = _sky.size
	ball.height = _sky.size * 2.0
	ball.radial_segments = 96
	ball.rings = 48
	var tones := PackedColorArray(_sky.planet.map(func(c: String) -> Color: return Color(c)))
	var planet := _show(ball, _material(load("res://shaders/real_planet.gdshader"), {"colors": tones, "air": Color(_sky.planet[2]).lightened(0.25), "noise": noise}), _far)
	planet.position = _sky.at
	planet.rotation = Vector3(0.35, 0.8, 0.3)
	if _sky.ring:
		_add_ring()


## A dome with a colour at every corner, blended across the faces.
func _add_nebula() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _sky.seed
	noise.frequency = 0.75
	noise.fractal_octaves = 4
	noise.domain_warp_enabled = true
	noise.domain_warp_amplitude = 0.9
	noise.domain_warp_frequency = 0.8
	var points := MeshKit.ico(5)
	var colors := PackedColorArray()
	var axis := Vector3(0.25, 0.9, 0.35).normalized()
	for p in points:
		var band := exp(-pow(p.dot(axis) / 0.45, 2.0))
		var cloud := clampf((noise.get_noise_3dv(p * 1.6) + 0.12) * 1.9, 0.0, 1.0) * (0.25 + 0.75 * band)
		var hue := smoothstep(-0.22, 0.22, noise.get_noise_3dv(p * 0.8 + Vector3(7, 3, 1)))
		var tint := (_sky.cloud[0] as Color).lerp(_sky.cloud[1], hue)
		colors.append((_sky.base as Color).lerp(tint, cloud * _sky.thick))
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_COLOR] = colors
	var dome := ArrayMesh.new()
	dome.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	material.disable_receive_shadows = true
	_show(dome, material, _far).scale = Vector3.ONE * 10500.0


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
	_show(st.commit(), material, _far)


func _add_planet() -> void:
	var noise := FastNoiseLite.new()
	noise.seed = _sky.seed + 13
	noise.frequency = 1.1
	noise.fractal_octaves = 3
	var snow := Gradient.new()
	snow.offsets = PackedFloat32Array([0.0, 0.35, 0.55, 0.75, 1.0])
	snow.colors = PackedColorArray(_sky.planet.map(func(c: String) -> Color: return Color(c)))
	var paint := func(d: Vector3) -> Color:
		var land := 0.5 + noise.get_noise_3dv(d * Vector3(1.2, 2.6, 1.2)) * 1.1
		return snow.sample(clampf(land + maxf(absf(d.y) - 0.72, 0.0) * 3.0, 0.0, 1.0))
	var planet := _show(MeshKit.globe(_sky.size, 4, paint), Style.hull(1.6), _far)
	planet.position = _sky.at
	planet.rotation = Vector3(0.35, 0.8, 0.3)
	if _sky.ring:
		_add_ring()


func _add_ring() -> void:
	var dark := Color(_sky.planet[0]).lerp(Color.BLACK, 0.2)
	var pale := Color(_sky.planet[3])
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var bands := SurfaceTool.new()
	bands.begin(Mesh.PRIMITIVE_TRIANGLES)
	var inner: float = _sky.size * 1.26
	var thin := 0.22 if Style.realistic else 1.0
	while inner < _sky.size * 1.94:
		var outer := inner + rng.randf_range(35.0, 170.0) * thin
		bands.set_color(dark.lerp(pale, rng.randf()))
		for i in 96:
			var a := Vector3(cos(TAU * i / 96), 0, sin(TAU * i / 96))
			var b := Vector3(cos(TAU * (i + 1) / 96), 0, sin(TAU * (i + 1) / 96))
			for p: Vector3 in [a * inner, b * inner, b * outer, a * inner, b * outer, a * outer]:
				bands.add_vertex(p)
		inner = outer + rng.randf_range(12.0, 60.0) * thin * thin
	var material := StandardMaterial3D.new()
	material.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	material.vertex_color_use_as_albedo = true
	material.vertex_color_is_srgb = true
	material.cull_mode = BaseMaterial3D.CULL_DISABLED
	var ring := _show(bands.commit(), material, _far)
	ring.position = _sky.at
	ring.rotation = Vector3(0.42, 0.0, 0.38)


func _add_rocks(arena: Arena) -> void:
	var material := Style.rock(0.5, _sky.rock)
	for variant in 6: # the last is smooth, for rocks so big that dents would show
		var group := arena.rocks.filter(func(r: Arena.Rock) -> bool: return r.variant == variant)
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		if Style.realistic:
			multi.mesh = MeshKit.smooth_rock(variant * 7 + 1) if variant < 5 else MeshKit.smooth_rock(40, 5, 0.45)
		else:
			multi.mesh = MeshKit.rock(variant * 7 + 1) if variant < 5 else MeshKit.rock(40, 3, 0.45)
		multi.instance_count = group.size()
		for i in group.size():
			multi.set_instance_transform(i, Transform3D(group[i].basis.scaled(Vector3.ONE * group[i].radius), group[i].position))
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = material
		_solids.add_child(node)


func _add_station(arena: Arena) -> void:
	var kit := MeshKit.new()
	for b in arena.blocks:
		if b.kind == 0: # raised bands break up the large plain walls
			var longest := b.half.max_axis_index()
			for step: float in [-0.6, 0.0, 0.6]:
				var size := b.half * 2.0 + Vector3.ONE * 1.6
				size[longest] = 5.0
				var shift := Vector3.ZERO
				shift[longest] = b.half[longest] * step
				kit.box(b.transform.translated_local(shift), size, Color(0.36, 0.42, 0.52))
		var paint: Color = [Color(0.50, 0.57, 0.66), Color(0.78, 0.42, 0.18), Color(1.0, 0.70, 0.30)][b.kind]
		kit.box(b.transform, b.half * 2.0, paint, b.kind == 2)
	if arena.blocks:
		_show(kit.commit(), Style.hull(0.4, _sky.hull, 40.0), _solids)


## Large structures, in chunks so that what is out of sight costs nothing.
func _add_pieces(arena: Arena) -> void:
	var kits := {}
	var soft := MeshKit.new() # earth and plants
	var clear := MeshKit.new()
	for piece: Piece in arena.pieces + arena.decor:
		var place := Vector3i((piece.middle / 500.0).round())
		var other := piece.glass or (piece.natural and Style.realistic)
		if not other and not kits.has(place):
			kits[place] = MeshKit.new()
		var kit: MeshKit = clear if piece.glass else soft if other else kits[place]
		for face in piece.faces:
			kit.face(face, piece.middle, piece.paint, piece.lit)
	var material := Style.hull(0.3, _sky.hull, 28.0)
	for kit: MeshKit in kits.values():
		_show(kit.commit(), material, _solids).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if Style.realistic and arena.pieces.any(func(p: Piece) -> bool: return p.natural):
		_show(soft.commit(), _material(load("res://shaders/real_soil.gdshader"), {"surface": Style.texture("ground")}), _solids).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if arena.pieces.any(func(p: Piece) -> bool: return p.glass):
		_show(clear.commit(), _material(preload("res://shaders/glass.gdshader")), _solids)


func _add_beacons(arena: Arena) -> void:
	if not arena.beacons:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in arena.beacons:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_color(b.color)
			st.set_uv(corner)
			st.set_uv2(Vector2(b.size, b.rate))
			st.add_vertex(b.position)
	_show(st.commit(), _material(preload("res://shaders/beacon.gdshader")), _solids)


func _add_gates(arena: Arena) -> void:
	var kit := MeshKit.new()
	var sides := 24
	for i in sides:
		if i % 6 == 0:
			continue # leave gaps, so that it reads as a hologram
		var a := Vector3(cos(TAU * i / sides), sin(TAU * i / sides), 0) * Arena.GATE_RADIUS
		var b := Vector3(cos(TAU * (i + 1) / sides), sin(TAU * (i + 1) / sides), 0) * Arena.GATE_RADIUS
		kit.beam(a, b, 1.3, Color.WHITE)
	var mesh := kit.commit()
	for g in arena.gates:
		var material := _material(preload("res://shaders/gate.gdshader"), {"tint": Color.BLACK})
		_gate_materials.append(material)
		var node := _show(mesh, material, _gates)
		node.transform = g
		_gate_nodes.append(node)
		_gate_tints.append(Color.BLACK)
