class_name SpaceView
extends MapView
## Everything seen outside the ship: light, sky, rocks, station and gates.

const GATE_TINTS: Array[Color] = [Color(1.0, 0.52, 0.08), Color(0.10, 0.80, 1.0), Color(0.16, 0.50, 0.92)] ## next, second, third
const GATE_SIZES: Array[float] = [1.0, 0.75, 0.6] ## how thick each of those is

const BENDING := 0.30 ## how strongly black holes bend the light of the stars

var _gate_materials: Array[ShaderMaterial] = []
var _gate_nodes: Array[MeshInstance3D] = []
var _gate_tints: Array[Color] = []
var _gate_sizes: Array[float] = []
var _next_gate := 0
var _gates := Node3D.new()
var _solids := Node3D.new()
var _movers: Array[MapMover] = []
var _moving: Array[Node3D] = [] ## what is drawn of each
var _sky: Dictionary ## colours from Maps
var _arena: Arena
var _holes: Array[HoleView] = []
var _debris: DebrisView
var carrier: CarrierView ## the alien one of the mission, on its map
var leviathan: LeviathanView ## and the beast of the other
var vault: VaultView ## and the keys of the third
var jupiter: JupiterSky ## the planet of its mission
var _boulders := {} ## rock -> [MultiMesh, number in it]
var _boulders_left := 0
var _shown_at := 0.0
var _bent: Array[ShaderMaterial] = [] ## backdrops whose light bends around black holes


func _init(arena: Arena) -> void:
	_arena = arena
	_sky = Maps.ALL[arena.map].sky
	add_child(_gates)
	add_child(_solids)
	_add_sky()
	_add_dust()
	_add_rocks(arena.rocks, _solids)
	_add_station(arena.blocks, _solids)
	_add_pieces(arena.pieces, arena.decor, _solids)
	_add_beacons(arena.beacons, _solids)
	for well in arena.wells:
		_holes.append(HoleView.new(well))
		_solids.add_child(_holes[-1])
	_add_movers(arena)
	_add_gates(arena)


func follow(eye: Vector3, velocity: Vector3) -> void:
	super(eye, velocity)
	if not _holes:
		return
	var wells := PackedVector4Array()
	for hole in _holes:
		var to := hole.well.position - eye
		var far := maxf(to.length(), hole.well.radius)
		to = to.normalized()
		wells.append(Vector4(to.x, to.y, to.z, BENDING * hole.well.radius / far if _solids.visible else 0.0))
	for material in _bent:
		material.set_shader_parameter("wells", wells)


func show_gates(value: bool) -> void:
	_gates.visible = value


## Rocks and station are hidden behind the menus.
func show_arena(value: bool) -> void:
	_solids.visible = value
	_dust_node.visible = value


## Puts the moving parts where they are at that time of the round.
func show_time(time: float) -> void:
	for i in _movers.size():
		var at := _movers[i].pose(time)
		_moving[i].visible = at.basis.x.length_squared() > 0.0001
		if _moving[i].visible:
			_moving[i].transform = at
	for hole in _holes:
		hole.show_time(time)
	if _debris:
		_debris.show_time(time)
	if jupiter:
		jupiter.show_time(time)
	if carrier:
		var now := Time.get_ticks_msec() / 1000.0
		carrier.show_time(time, clampf(now - _shown_at, 0.0, 0.1))
		_shown_at = now
	if leviathan:
		var now := Time.get_ticks_msec() / 1000.0
		leviathan.show_time(time, clampf(now - _shown_at, 0.0, 0.1))
		_shown_at = now
	if vault:
		var now := Time.get_ticks_msec() / 1000.0
		vault.show_time(time, clampf(now - _shown_at, 0.0, 0.1))
		_shown_at = now
	if not _boulders.is_empty() and _arena.rocks.size() != _boulders_left:
		_show_boulders()


func _add_movers(arena: Arena) -> void:
	for mover in arena.movers:
		if not mover.drawn:
			continue
		var node := Node3D.new()
		_solids.add_child(node)
		_add_rocks(mover.solids.rocks, node)
		_add_station(mover.solids.blocks, node)
		_add_pieces(mover.solids.pieces, mover.decor, node)
		_add_beacons(mover.beacons, node)
		_movers.append(mover)
		_moving.append(node)
	if arena.movers.any(func(m: MapMover) -> bool: return m is Horizon.Fall):
		_debris = DebrisView.new(arena.movers, _debris_mesh, [Style.rock(0.5, _sky.rock), Style.hull(0.4, _sky.hull, 40.0)] as Array[Material])
		_solids.add_child(_debris)
	if arena.carrier:
		var sections: Array[Node3D] = []
		for section in arena.carrier.sections:
			var node := Node3D.new()
			_add_pieces(section.solids.pieces, section.decor, node)
			sections.append(node)
		carrier = CarrierView.new(arena.carrier, sections)
		_solids.add_child(carrier)
	if arena.leviathan:
		leviathan = LeviathanView.new(arena.leviathan)
		_solids.add_child(leviathan)
	if arena.vault:
		vault = VaultView.new(arena.vault, jupiter)
		_solids.add_child(vault)
	show_time(arena.time)


## Shows the next three gates, boldest first. They grow in rather than pop.
func highlight_gate(index: int) -> void:
	_next_gate = index


func _process(dt: float) -> void:
	if not _gates.visible:
		return
	for g in _gate_materials.size():
		var place := posmod(g - _next_gate, _gate_materials.size())
		var ahead := place < GATE_TINTS.size()
		var ease_in := 1.0 - exp(-5.0 * dt)
		if ahead: # one that has been passed keeps its colour while it shrinks
			_gate_tints[g] = GATE_TINTS[place] if _gate_sizes[g] < 0.02 else _gate_tints[g].lerp(GATE_TINTS[place], ease_in)
		_gate_sizes[g] = lerpf(_gate_sizes[g], GATE_SIZES[place] if ahead else 0.0, ease_in)
		_gate_nodes[g].visible = _gate_sizes[g] > 0.02
		for material: ShaderMaterial in [_gate_materials[g], _gate_materials[g].next_pass]:
			material.set_shader_parameter("tint", _gate_tints[g])
			material.set_shader_parameter("size", _gate_sizes[g])
			material.set_shader_parameter("pulse", 1.0 if place == 0 else 0.0)


func _add_sky() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = (_sky.base as Color) * 0.45
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.55, 0.63, 0.80)
	environment.ambient_light_energy = 0.42
	_add_sun(_sky.sun, _sky.light)
	if _arena.map == "jupiter":
		jupiter = JupiterSky.new()
		_far.add_child(jupiter)
	if Style.realistic:
		_add_real_sky()
		return
	_add_nebula()
	_add_stars()
	if _arena.wells:
		for node: MeshInstance3D in _far.get_children(): # painted corner by corner, so they can move
			var bent := _material(preload("res://shaders/bent_sky.gdshader"))
			node.material_override = bent
			node.extra_cull_margin = 16384.0
			_bent.append(bent)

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
	var space := _material(load("res://shaders/real_space_sky.gdshader"), {"base": _sky.base, "cloud_a": _sky.cloud[0], "cloud_b": _sky.cloud[1], "sun_light": _sky.light,
		"sun": _sky.sun.normalized(), "thick": _sky.thick, "offset": _sky.seed * 0.137, "noise": noise})
	_bent.append(space)
	_show_sky(dome, space)
	var disc := SphereMesh.new()
	disc.radius = 95.0
	disc.height = 190.0
	var glare := StandardMaterial3D.new()
	glare.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	glare.albedo_color = (_sky.light as Color).lerp(Color.WHITE, 0.6) * 4.0
	_show(disc, glare, _far).position = _sky.sun.normalized() * 8000.0
	if _sky.size <= 0.0:
		return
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


func _add_planet() -> void:
	if _sky.size <= 0.0:
		return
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


## In groups of near ones, so that what is out of sight costs nothing.
func _add_rocks(rocks: Array[Arena.Rock], parent: Node3D) -> void:
	if not rocks:
		return
	var material := Style.rock(0.5, _sky.rock)
	for variant in 6: # the last is smooth, for rocks so big that dents would show
		var groups := {}
		for rock in rocks:
			if rock.variant == variant:
				groups.get_or_add(Vector3i((rock.position / 500.0).round()), []).append(rock)
		if groups.is_empty():
			continue
		var mesh := _rock_mesh(variant)
		for group: Array in groups.values():
			var multi := MultiMesh.new()
			multi.transform_format = MultiMesh.TRANSFORM_3D
			multi.mesh = mesh
			multi.instance_count = group.size()
			for i in group.size():
				multi.set_instance_transform(i, _rock_place(group[i]))
				if _arena.leviathan or _arena.vault:
					_boulders[group[i]] = [multi, i]
			var node := MultiMeshInstance3D.new()
			node.multimesh = multi
			node.material_override = material
			parent.add_child(node)


static func _rock_place(rock: Arena.Rock) -> Transform3D:
	return Transform3D(rock.basis.scaled(Vector3.ONE * rock.radius), rock.position)


## Leaves out the rocks that something big has crushed.
func _show_boulders() -> void:
	_boulders_left = _arena.rocks.size()
	for rock: Arena.Rock in _boulders:
		_boulders[rock][0].set_instance_transform(_boulders[rock][1], _rock_place(rock) if rock in _arena.rocks else Transform3D(Basis.from_scale(Vector3.ONE * 0.0001), rock.position))


func _rock_mesh(variant: int) -> ArrayMesh:
	if Style.realistic:
		return MeshKit.smooth_rock(variant * 7 + 1) if variant < 5 else MeshKit.smooth_rock(40, 5, 0.45)
	return MeshKit.rock(variant * 7 + 1) if variant < 5 else MeshKit.rock(40, 3, 0.45)


func _debris_mesh(fall: Horizon.Fall) -> ArrayMesh:
	return _rock_mesh(fall.kind) if fall.solids.rocks else _block_mesh(fall.solids.blocks)


func _add_station(blocks: Array[Arena.Block], parent: Node3D) -> void:
	if blocks:
		_show(_block_mesh(blocks), Style.hull(0.4, _sky.hull, 40.0), parent)


static func _block_mesh(blocks: Array[Arena.Block]) -> ArrayMesh:
	var kit := MeshKit.new()
	for b in blocks:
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
	return kit.commit()


## Large structures, in chunks so that what is out of sight costs nothing.
func _add_pieces(pieces: Array[Piece], decor: Array[Piece], parent: Node3D) -> void:
	var kits := {}
	var soft := MeshKit.new() # earth and plants
	var clear := MeshKit.new()
	for piece: Piece in pieces + decor:
		var place := Vector3i((piece.middle / 500.0).round())
		var other := piece.glass or (piece.natural and Style.realistic)
		if not other and not kits.has(place):
			kits[place] = MeshKit.new()
		var kit: MeshKit = clear if piece.glass else soft if other else kits[place]
		for face in piece.faces:
			kit.face(face, piece.middle, piece.paint, piece.lit)
	var material := Style.hull(0.3, _sky.hull, 28.0)
	for kit: MeshKit in kits.values():
		_show(kit.commit(), material, parent).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if Style.realistic and pieces.any(func(p: Piece) -> bool: return p.natural):
		_show(soft.commit(), _material(load("res://shaders/real_soil.gdshader"), {"surface": Style.texture("ground")}), parent).cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_ON
	if pieces.any(func(p: Piece) -> bool: return p.glass):
		_show(clear.commit(), _material(preload("res://shaders/glass.gdshader")), parent)


func _add_beacons(beacons: Array[Arena.Beacon], parent: Node3D) -> void:
	if not beacons:
		return
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for b in beacons:
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
			st.set_color(b.color)
			st.set_uv(corner)
			st.set_uv2(Vector2(b.size, b.rate))
			st.add_vertex(b.position)
	_show(st.commit(), _material(preload("res://shaders/beacon.gdshader")), parent)


func _add_gates(arena: Arena) -> void:
	var mesh := _hoop()
	var shader := preload("res://shaders/gate.gdshader")
	for g in arena.gates:
		var material := _material(shader, {"size": 0.0})
		material.next_pass = _material(shader, {"size": 0.0, "casing": true})
		_gate_materials.append(material)
		var node := _show(mesh, material, _gates)
		node.transform = g
		_gate_nodes.append(node)
		_gate_tints.append(GATE_TINTS[0])
		_gate_sizes.append(0.0)


## A tube without thickness: the shader moves each corner out along its normal.
func _hoop() -> ArrayMesh:
	const SIDES := 72
	const AROUND := 8
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var corners := PackedInt32Array()
	for i in SIDES:
		var out := Vector3(cos(TAU * i / SIDES), sin(TAU * i / SIDES), 0)
		for j in AROUND:
			points.append(out * Arena.GATE_RADIUS)
			normals.append(out * cos(TAU * j / AROUND) + Vector3.BACK * sin(TAU * j / AROUND))
			var a := i * AROUND + j
			var b := i * AROUND + (j + 1) % AROUND
			var c := (i + 1) % SIDES * AROUND + j
			var d := (i + 1) % SIDES * AROUND + (j + 1) % AROUND
			corners.append_array([a, b, c, b, d, c])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	var reach := Arena.GATE_RADIUS + 12.0
	mesh.custom_aabb = AABB(Vector3(-reach, -reach, -12), Vector3(reach * 2, reach * 2, 24))
	return mesh
