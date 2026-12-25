class_name Hangar
extends Node3D
## The hangar the menus are in: a long hall that opens to space at its far end (-Z).
## The floor is at y = 0. Ships stand on cradles, see `stand`.

const HALF := 50.0 ## width from the middle to the walls
const FRONT := -78.0 ## where the hall opens
const BACK := 56.0
const BAY := 16.75 ## length of one section
const PROFILE: Array[Vector2] = [Vector2(50, 0), Vector2(50, 13), Vector2(43, 23), Vector2(27, 30), Vector2(0, 30)]

const NAVY := Color(0.22, 0.26, 0.34)
const PLATE := Color(0.36, 0.42, 0.52)
const RIB := Color(0.46, 0.52, 0.62)
const STEEL := Color(0.62, 0.68, 0.76)
const BLACK := Color(0.06, 0.07, 0.10)
const AMBER := Color(1.0, 0.62, 0.26)
const COLD := Color(0.62, 0.86, 1.0)
const WHITE := Color(0.95, 0.97, 1.0)
const FLOOR_LAYER := 4 ## render layer the mirror leaves out

var environment := Environment.new()
var awake := true: ## off while nobody looks: then the floor's mirror rests
	set(value):
		awake = value
		_rest()
var mirror_size := 0.5: ## of the window; 0 for none
	set(value):
		mirror_size = value
		_rest()
var _mirror := SubViewport.new()
var _eye := Camera3D.new()
var _floor_material := ShaderMaterial.new()
var _figures: Array[PilotFigure] = []


func _init() -> void:
	_add_air()
	var sections := roundi((BACK - FRONT) / BAY)
	for n in sections:
		_add_section(FRONT + n * BAY, n)
	_add_mouth()
	_add_end()
	_add_floor()
	_add_rig()
	_add_lamps()
	_add_things()
	_eye.environment = environment.duplicate()
	_eye.environment.glow_enabled = false
	_rest()


func _rest() -> void:
	var on := awake and mirror_size > 0.0
	_mirror.render_target_update_mode = SubViewport.UPDATE_ALWAYS if on else SubViewport.UPDATE_DISABLED
	_floor_material.set_shader_parameter("shine", 1.0 if mirror_size > 0.0 else 0.0)


func _process(_dt: float) -> void:
	var camera := get_viewport().get_camera_3d()
	if camera and awake and mirror_size > 0.0:
		reflect(camera)


## Puts the second camera where the first would be seen from under the floor. Its picture
## is upside down, which the floor's shader knows.
func reflect(camera: Camera3D) -> void:
	var window := get_viewport().get_visible_rect().size
	var wanted := Vector2i(Vector2(get_tree().root.size) * mirror_size)
	if _mirror.size != wanted and window.x > 0:
		_mirror.size = wanted
	var t := camera.global_transform
	var flip := func(v: Vector3) -> Vector3: return Vector3(v.x, -v.y, v.z)
	_eye.fov = camera.fov
	_eye.near = camera.near
	_eye.far = camera.far
	_eye.h_offset = camera.h_offset
	_eye.v_offset = -camera.v_offset
	_eye.global_transform = Transform3D(Basis(flip.call(t.basis.x), -flip.call(t.basis.y), flip.call(t.basis.z)), flip.call(t.origin))


## A ship on its cradle, turned by `turn` degrees; 0 looks out of the hall.
func stand(model: ShipModel, id: String, at: Vector3, turn: float) -> Node3D:
	var fit: Dictionary = Boarding.FIT[id]
	var holder := Node3D.new()
	holder.position = at
	holder.rotation.y = deg_to_rad(turn)
	model.position.y = -fit.deck + 0.25
	holder.add_child(model)
	var k := MeshKit.new()
	k.mirror = true
	for hold: Vector3 in fit.holds:
		var top := hold + model.position
		var foot := Vector3(hold.x * 1.0 + (0.9 if hold.x < 0.1 else 0.0), 0, hold.z + 0.6)
		k.beam(foot + Vector3(0, 0.25, 0), top - Vector3(0, 0.15, 0), 0.34, STEEL)
		k.beam(foot + Vector3(0, 0.25, 1.6), top - Vector3(0, 0.25, 0), 0.22, STEEL)
		_box(k, top + Vector3(0, -0.05, 0), Vector3(0.8, 0.18, 1.3), Color("ff781f"))
		_box(k, foot + Vector3(0, 0.14, 0.8), Vector3(1.4, 0.28, 3.0), NAVY)
	k.mirror = false
	_show(k.commit(), holder)
	return holder


## Someone who works here. `doing` is "stand", "point", "kneel" or "tablet".
func add_crew(at: Vector3, turn: float, doing: String, accent := Color("ffb02e")) -> void:
	var who := PilotFigure.new(accent)
	who.position = at
	who.rotation.y = deg_to_rad(turn)
	add_child(who)
	var feet: Array[Transform3D] = [Transform3D(Basis(Vector3.UP, 0.15), Vector3(-0.13, 0, 0.04)), Transform3D(Basis(Vector3.UP, -0.15), Vector3(0.14, 0, -0.06))]
	var hips := Transform3D(Basis.IDENTITY, Vector3(0, 0.89, 0))
	var hands: Array[Vector3] = [Vector3(-0.30, 0.82, -0.08), Vector3(0.31, 0.82, -0.04)]
	var gaze := Basis.IDENTITY
	match doing:
		"point":
			hands[1] = Vector3(0.34, 1.62, -0.52)
			gaze = Basis(Vector3.RIGHT, 0.2)
		"tablet":
			hands = [Vector3(-0.12, 1.12, -0.34), Vector3(0.12, 1.12, -0.34)]
			gaze = Basis(Vector3.RIGHT, -0.45)
			var pad := MeshInstance3D.new()
			var k := MeshKit.new()
			k.box(Transform3D(Basis(Vector3.RIGHT, 0.9), Vector3(0, 1.17, -0.37)), Vector3(0.30, 0.02, 0.22), COLD, true)
			pad.mesh = k.commit()
			pad.material_override = Style.hull(0.3)
			who.add_child(pad)
		"kneel":
			hips.origin = Vector3(0, 0.50, 0.05)
			hips.basis = Basis(Vector3.RIGHT, -0.25)
			feet = [Transform3D(Basis.IDENTITY, Vector3(-0.15, 0, -0.32)), Transform3D(Basis(Vector3.RIGHT, -0.7), Vector3(0.15, 0.05, 0.42))]
			hands = [Vector3(-0.10, 0.72, -0.62), Vector3(0.10, 0.74, -0.64)]
			gaze = Basis(Vector3.RIGHT, -0.35)
	who.pose(hips, feet, hands, gaze)
	_figures.append(who)


## A welder's spark: a hard white point, its light, and drops of hot metal.
func add_sparks(at: Vector3) -> Node3D:
	var place := Node3D.new()
	place.position = at
	add_child(place)
	var light := OmniLight3D.new()
	light.position = Vector3(0, 0.2, 0)
	light.light_color = Color(0.75, 0.88, 1.0)
	light.light_energy = 5.0
	light.omni_range = 9.0
	place.add_child(light)
	var rng := RandomNumberGenerator.new()
	rng.seed = 5
	var k := MeshKit.new()
	_box(k, Vector3.ZERO, Vector3.ONE * 0.16, Color(1.6, 1.8, 2.0), true)
	for n in 46:
		var way := Vector3(rng.randfn(), rng.randf_range(0.0, 2.0), rng.randfn()).normalized() * rng.randf_range(1.5, 4.0)
		var t := rng.randf_range(0.05, 0.75)
		var p := func(time: float) -> Vector3: return way * time + Vector3(0, -4.9 * time * time, 0)
		var a: Vector3 = p.call(t)
		if a.y > 0.03 - at.y:
			k.beam(a, p.call(t + 0.035), 0.025, Color(1.5, 0.95, 0.45), true)
	_show(k.commit(), place, 3.0)
	return place


# Building ---------------------------------------------------------------------------

func _show(mesh: Mesh, parent: Node3D, glow := 1.6, tile := 9.0) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = Style.hull(0.12, Color.WHITE, tile, glow)
	parent.add_child(node)
	return node


static func _box(k: MeshKit, at: Vector3, size: Vector3, color: Color, lit := false) -> void:
	k.box(Transform3D(Basis.IDENTITY, at), size, color, lit)


## A plank between two points of the hall's cross-section, `long` along it.
static func _span(k: MeshKit, a: Vector2, b: Vector2, z: float, long: float, thick: float, color: Color, lit := false) -> void:
	var way := (b - a).normalized()
	var out := Vector2(way.y, -way.x)
	var mid := (a + b) * 0.5
	k.box(Transform3D(Basis(Vector3(way.x, way.y, 0), Vector3(out.x, out.y, 0), Vector3(0, 0, way.x * out.y - way.y * out.x)), Vector3(mid.x, mid.y, z)), Vector3(a.distance_to(b), thick, long), color, lit)


func _add_section(z: float, n: int) -> void:
	var k := MeshKit.new()
	k.shade_variation = 0.03
	k.mirror = true
	var mid := z + BAY * 0.5
	var bay := n % 2 == 1 # an alcove, or a plain wall
	# Skin of the walls and roof
	if bay:
		_span(k, Vector2(HALF + 0.3, 10.5), Vector2(HALF + 0.3, 13), mid, BAY, 0.6, NAVY)
		_box(k, Vector3(HALF + 9, 5.2, mid), Vector3(0.5, 10.6, BAY), PLATE)
		_box(k, Vector3(HALF + 4.5, 10.5, mid), Vector3(9.5, 0.5, BAY), NAVY)
		for e: float in [-1, 1]:
			_box(k, Vector3(HALF + 4.5, 5.2, mid + e * (BAY * 0.5 - 0.3)), Vector3(9.5, 10.6, 0.6), NAVY)
		_box(k, Vector3(HALF + 3.0, 10.12, mid), Vector3(0.7, 0.12, BAY - 4.0), AMBER, true)
		# What is kept in there
		for r in 3:
			_box(k, Vector3(HALF + 7.6, 1.6 + r * 2.7, mid), Vector3(2.0, 0.16, BAY - 3.4), STEEL)
			for c in 5:
				var tone: Color = [PLATE, Color("b4581c"), RIB, NAVY, STEEL][(c * 2 + r * 3 + n) % 5]
				_box(k, Vector3(HALF + 7.5, 1.68 + r * 2.7 + 0.75, mid + (c - 2) * 2.5), Vector3(1.6, 1.5, 1.9), tone)
	else:
		_span(k, Vector2(HALF + 0.3, 0), Vector2(HALF + 0.3, 13), mid, BAY, 0.6, NAVY)
		for r in 3:
			_box(k, Vector3(HALF - 0.05, 2.1 + r * 3.0, mid), Vector3(0.35, 2.6, BAY - 5.0), PLATE)
		_box(k, Vector3(HALF - 0.35, 5.1, mid + 3.0), Vector3(0.3, 1.5, 2.4), BLACK)
		_box(k, Vector3(HALF - 0.52, 5.1, mid + 3.0), Vector3(0.06, 1.1, 2.0), Color(0.12, 0.42, 0.58), true)
		_box(k, Vector3(HALF - 0.4, 1.3, mid - 2.5), Vector3(0.7, 2.2, 3.0), RIB)
		for t in 3:
			k.beam(Vector3(HALF - 0.5, 2.4, mid - 3.4 + t * 0.9), Vector3(HALF - 0.5, 10.6, mid - 3.4 + t * 0.9), 0.28, [Color("b4581c"), STEEL, STEEL][t])
	for i in range(1, 4):
		_span(k, PROFILE[i], PROFILE[i + 1], mid, BAY, 0.6, NAVY)
		if i < 3:
			_span(k, PROFILE[i].lerp(PROFILE[i + 1], 0.12) - Vector2(0.5, 0.5), PROFILE[i].lerp(PROFILE[i + 1], 0.88) - Vector2(0.5, 0.5), mid, BAY - 5.0, 0.3, PLATE)
	# Roof: beams along the hall and pipes between them
	_box(k, Vector3(15, 28.6, mid), Vector3(1.2, 2.4, BAY), RIB)
	_box(k, Vector3(15, 27.3, mid), Vector3(2.4, 0.3, BAY), PLATE)
	_box(k, Vector3(20.5, 29.0, mid), Vector3(0.9, 0.9, BAY), STEEL)
	_box(k, Vector3(22.0, 29.2, mid), Vector3(0.6, 0.6, BAY), Color("b4581c"))
	_box(k, Vector3(7.5, 29.5, mid), Vector3(9.0, 0.3, BAY - 5.0), PLATE)
	# Walkway along the wall
	_box(k, Vector3(HALF - 2.0, 11.6, mid), Vector3(4.6, 0.35, BAY), PLATE)
	_box(k, Vector3(HALF - 4.32, 11.6, mid), Vector3(0.12, 0.5, BAY), RIB)
	_box(k, Vector3(HALF - 4.4, 11.40, mid), Vector3(0.10, 0.10, BAY), COLD, true)
	for h: float in [12.35, 12.9]:
		_box(k, Vector3(HALF - 4.2, h, mid), Vector3(0.07, 0.07, BAY), STEEL)
	for p in 6:
		_box(k, Vector3(HALF - 4.2, 12.3, z + (p + 0.5) * BAY / 6.0), Vector3(0.08, 1.2, 0.08), STEEL)
	_show(k.commit(), self, 1.9)
	# The rib at the start of the section, with lamps set into it
	var r := MeshKit.new()
	r.mirror = true
	for i in 4:
		var a := PROFILE[i] - Vector2(1.3, 0.0 if i == 0 else 0.9)
		var b := PROFILE[i + 1] - Vector2(1.3 if i < 3 else 0.0, 0.9)
		_span(r, a, b, z, 2.6, 2.4, RIB)
		_span(r, a.lerp(b, 0.04), b.lerp(a, 0.04), z, 1.3, 2.9, NAVY)
		if i in [1, 2]:
			_span(r, a.lerp(b, 0.12), b.lerp(a, 0.12), z, 0.42, 3.04, WHITE, true)
	_box(r, Vector3(HALF - 1.6, 1.4, z), Vector3(3.6, 2.8, 3.4), PLATE)
	_box(r, Vector3(HALF - 3.45, 1.9, z), Vector3(0.1, 0.24, 1.8), AMBER, true)
	_show(r.commit(), self, 1.9)


## The frame around the opening, the field that holds the air, and the ramp outside.
func _add_mouth() -> void:
	var k := MeshKit.new()
	k.mirror = true
	var z := FRONT - 1.0
	for i in 4:
		var a := PROFILE[i] - Vector2(2.6, 0.0 if i == 0 else 2.0)
		var b := PROFILE[i + 1] - Vector2(2.6 if i < 3 else 0.0, 2.0)
		_span(k, a, b, z, 6.0, 5.4, RIB)
		_span(k, a, b, z + 2.2, 2.6, 6.2, NAVY)
		_span(k, a.lerp(b, 0.02), b.lerp(a, 0.02), z + 3.1, 0.5, 6.35, COLD, true)
	for n in 9: # warning stripes on the pillars
		k.box(Transform3D(Basis(Vector3.BACK, 0.6), Vector3(HALF - 3.6, 1.2 + n * 1.35, z + 3.55)), Vector3(3.4, 0.55, 0.1), Color("ff8a1f") if n % 2 == 0 else BLACK)
	_box(k, Vector3(9, -0.6, z - 16), Vector3(18, 1.0, 30), PLATE)
	for n in 6:
		_box(k, Vector3(17.4, 0.0, z - 3 - n * 5), Vector3(0.4, 0.25, 2.0), COLD, true)
	_show(k.commit(), self, 2.2)
	var field := MeshInstance3D.new()
	var sheet := QuadMesh.new()
	sheet.size = Vector2(HALF * 2 - 8, 26)
	field.mesh = sheet
	field.position = Vector3(0, 13, FRONT - 0.5)
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/air_curtain.gdshader")
	field.material_override = m
	add_child(field)


func _add_end() -> void:
	var k := MeshKit.new()
	_box(k, Vector3(0, 15, BACK + 0.5), Vector3(HALF * 2 + 2, 32, 1), NAVY)
	for x in range(-3, 4):
		_box(k, Vector3(x * 9.4, 9, BACK - 0.2), Vector3(8.6, 17.4, 0.5), PLATE)
	_box(k, Vector3(0, 18.6, BACK - 0.6), Vector3(68, 0.4, 0.2), AMBER, true)
	_show(k.commit(), self)


func _add_floor() -> void:
	var k := MeshKit.new()
	k.shade_variation = 0.0
	var deck := Color(0.20, 0.23, 0.28)
	var flat := func(points: Array, y: float, color: Color) -> void:
		var f := PackedVector3Array()
		for p: Vector2 in points:
			f.append(Vector3(p.x, y, p.y))
		k.face(f, Vector3(0, -1000, 0), color)
	flat.call([Vector2(-60, FRONT - 3), Vector2(60, FRONT - 3), Vector2(60, BACK), Vector2(-60, BACK)], 0.0, deck)
	# Paint on the floor
	var line := Color(0.72, 0.75, 0.80)
	var orange := Color(0.80, 0.47, 0.20)
	var stripe := func(x0: float, x1: float, z0: float, z1: float, color: Color) -> void:
		flat.call([Vector2(x0, z0), Vector2(x1, z0), Vector2(x1, z1), Vector2(x0, z1)], 0.012, color)
	for s: float in [-1, 1]:
		stripe.call(s * 17.0 - 0.18, s * 17.0 + 0.18, FRONT, -19.0, line)
		stripe.call(s * 38.0 - 0.18, s * 38.0 + 0.18, FRONT, BACK, orange)
		for n in 26: # keep clear
			var z := FRONT + 2 + n * 5.0
			flat.call([Vector2(s * 38.7, z), Vector2(s * 40.2, z + 1.4), Vector2(s * 40.2, z + 2.9), Vector2(s * 38.7, z + 1.5)], 0.012, orange)
	for n in 7: # arrows on the way out
		var z := -26.0 - n * 7.0
		for s: float in [-1, 1]:
			flat.call([Vector2(0, z - 2.2), Vector2(s * 2.6, z), Vector2(s * 2.6, z + 1.1), Vector2(0, z - 1.1)], 0.012, line)
	for i in 72: # the pad
		var a := TAU * i / 72
		var b := TAU * (i + 1) / 72
		var ring := func(r0: float, r1: float, color: Color) -> void:
			flat.call([Vector2(cos(a), sin(a)) * r0, Vector2(cos(b), sin(b)) * r0, Vector2(cos(b), sin(b)) * r1, Vector2(cos(a), sin(a)) * r1], 0.014, color)
		ring.call(16.4, 16.8, line)
		if i % 6 < 3:
			ring.call(14.6, 15.6, orange)
	var node := MeshInstance3D.new()
	node.mesh = k.commit()
	_floor_material.shader = load("res://shaders/hangar_floor.gdshader")
	node.material_override = _floor_material
	node.layers = 1 << (FLOOR_LAYER - 1)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)
	if Style.realistic:
		_floor_material.set_shader_parameter("textured", true)
		_floor_material.set_shader_parameter("surface", Style.texture("hull"))
	_mirror.msaa_3d = Viewport.MSAA_2X
	_mirror.add_child(_eye)
	_eye.cull_mask = 0xFFFFF & ~(1 << (FLOOR_LAYER - 1))
	add_child(_mirror)
	_floor_material.set_shader_parameter("mirror", _mirror.get_texture())


## The lamps that hang over the pad, on a crane that runs along the hall.
func _add_rig() -> void:
	var k := MeshKit.new()
	for z: float in [-7.0, 7.0]:
		_box(k, Vector3(0, 26.0, z), Vector3(64, 1.5, 1.6), RIB)
		_box(k, Vector3(0, 25.1, z), Vector3(64, 0.3, 2.2), PLATE)
	for x: float in [-9.0, 9.0]:
		_box(k, Vector3(x, 24.6, 0), Vector3(1.0, 0.8, 18), STEEL)
		_box(k, Vector3(x, 24.0, 0), Vector3(1.6, 0.5, 13), BLACK)
		_box(k, Vector3(x, 23.72, 0), Vector3(1.1, 0.08, 12.4), WHITE, true)
	k.beam(Vector3(24, 25.5, 3), Vector3(24, 17.5, 3), 0.12, STEEL)
	_box(k, Vector3(24, 17.0, 3), Vector3(1.4, 1.2, 0.9), Color("ff8a1f"))
	_show(k.commit(), self, 2.6)
	for x: float in [-9.0, 9.0]:
		_add_cone(Vector3(x, 23.6, 0), Vector2(1.2, 6.4), Vector2(9.0, 13.0), 23.0, Color(0.72, 0.86, 1.0), 0.085)


## A beam of light in dusty air, from a lamp of one size to a patch of another.
func _add_cone(at: Vector3, small: Vector2, wide: Vector2, tall: float, tint: Color, power: float) -> void:
	const SIDES := 40
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for i in SIDES:
		var quad: Array[Array] = []
		for step: Vector2 in [Vector2(i, 0), Vector2(i + 1, 0), Vector2(i + 1, 1), Vector2(i, 1)]:
			var a := TAU * step.x / SIDES
			var size := small.lerp(wide, step.y)
			quad.append([Vector3(cos(a) * size.x, -tall * step.y, sin(a) * size.y), Vector3(cos(a) / size.x, 0, sin(a) / size.y).normalized(), Vector2(step.x / SIDES, step.y)])
		for c: int in [0, 1, 2, 0, 2, 3]:
			st.set_normal(quad[c][1])
			st.set_uv(quad[c][2])
			st.add_vertex(quad[c][0])
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.position = at
	var m := ShaderMaterial.new()
	m.shader = load("res://shaders/light_cone.gdshader")
	m.set_shader_parameter("tint", tint)
	m.set_shader_parameter("power", power)
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(node)


func _add_air() -> void:
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = Color(0.01, 0.015, 0.03)
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(0.42, 0.55, 0.80)
	environment.ambient_light_energy = 0.55
	environment.tonemap_mode = Environment.TONE_MAPPER_FILMIC
	environment.tonemap_white = 3.0
	environment.glow_enabled = true
	environment.glow_intensity = 0.7
	environment.glow_bloom = 0.02
	environment.glow_hdr_threshold = 1.0
	# What shiny paint mirrors: a dark hall with long lamps overhead
	var room := Image.create(256, 128, false, Image.FORMAT_RGBF)
	for y in 128:
		for x in 256:
			var up := cos(PI * (y + 0.5) / 128.0)
			var c := Color(0.035, 0.05, 0.08).lerp(Color(0.10, 0.13, 0.19), smoothstep(-0.2, 0.7, up))
			var turn := TAU * (x + 0.5) / 256.0
			if up > 0.72 and absf(sin(turn)) * sqrt(1.0 - up * up) > 0.16 and absf(sin(turn)) * sqrt(1.0 - up * up) < 0.40:
				c = Color(3.4, 3.8, 4.3)
			elif absf(up - 0.36) < 0.035 and absf(fmod(turn, TAU / 12.0) - TAU / 24.0) < 0.18:
				c = Color(1.6, 1.8, 2.0)
			elif absf(up - 0.06) < 0.03 and absf(fmod(turn + 0.2, TAU / 7.0) - TAU / 14.0) < 0.14:
				c = Color(1.8, 1.0, 0.42)
			room.set_pixel(x, y, c)
	var air := PanoramaSkyMaterial.new()
	air.panorama = ImageTexture.create_from_image(room)
	var sky := Sky.new()
	sky.sky_material = air
	sky.radiance_size = Sky.RADIANCE_SIZE_256
	environment.sky = sky
	environment.reflected_light_source = Environment.REFLECTION_SOURCE_SKY if Style.realistic else Environment.REFLECTION_SOURCE_DISABLED
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_light_color = Color(0.16, 0.25, 0.40)
	environment.fog_density = 0.42
	environment.fog_depth_begin = 25.0
	environment.fog_depth_end = 190.0
	environment.fog_depth_curve = 1.2
	environment.fog_sky_affect = 0.0


func _add_lamps() -> void:
	var spot := func(at: Vector3, to: Vector3, angle: float, color: Color, power: float, reach: float, shadow := false) -> SpotLight3D:
		var s := SpotLight3D.new()
		add_child(s)
		s.look_at_from_position(at, to, Vector3.UP if absf((to - at).normalized().y) < 0.95 else Vector3.RIGHT)
		s.spot_angle = angle
		s.spot_angle_attenuation = 2.2
		s.spot_attenuation = 0.6
		s.spot_range = reach
		s.light_color = color
		s.light_energy = power
		s.shadow_enabled = shadow
		s.shadow_blur = 1.6
		return s
	spot.call(Vector3(-9, 23.5, 5), Vector3(0, 0, 0), 48.0, Color(0.93, 0.97, 1.0), 8.0, 48.0, true)
	spot.call(Vector3(9, 23.5, -4), Vector3(0, 0, 0), 48.0, Color(0.80, 0.90, 1.0), 3.0, 48.0)
	spot.call(Vector3(0, 14, FRONT + 4), Vector3(0, 2, 0), 40.0, Color(0.45, 0.68, 1.0), 5.0, 120.0) # daylight from outside
	for n in 8:
		if n % 2 == 1:
			for s: float in [-1, 1]:
				var o := OmniLight3D.new()
				o.position = Vector3(s * (HALF + 1.0), 7.5, FRONT + (n + 0.5) * BAY)
				o.light_color = AMBER
				o.light_energy = 7.0
				o.omni_range = 24.0
				add_child(o)
	for n in 3: # along the walkways
		for s: float in [-1, 1]:
			var o := OmniLight3D.new()
			o.position = Vector3(s * 41.0, 15.5, FRONT + 18 + n * 36.0)
			o.light_color = Color(0.70, 0.84, 1.0)
			o.light_energy = 3.5
			o.omni_range = 30.0
			add_child(o)
	for n in 4:
		var o := OmniLight3D.new()
		o.position = Vector3(0, 23, FRONT + 14 + n * 34.0)
		o.light_color = Color(0.62, 0.78, 1.0)
		o.light_energy = 3.2
		o.omni_range = 60.0
		o.omni_attenuation = 0.6
		add_child(o)


## Carts, tanks, crates and people around the pad.
func _add_things() -> void:
	var k := MeshKit.new()
	var orange := Color("d9661a")
	var crate := func(at: Vector3, size: Vector3, color: Color) -> void:
		_box(k, at + Vector3(0, size.y * 0.5, 0), size, color)
		for e: float in [-1, 1]:
			_box(k, at + Vector3(e * size.x * 0.32, size.y * 0.5, 0), Vector3(0.14, size.y + 0.06, size.z + 0.06), NAVY)
	for p: Array in [[Vector3(-27, 0, -14), 1.0], [Vector3(29, 0, -22), 1.2], [Vector3(-31, 0, 14), 1.0], [Vector3(30, 0, 12), 1.0], [Vector3(27, 0, -48), 1.3], [Vector3(-26, 0, -50), 1.3]]:
		var at: Vector3 = p[0]
		var s: float = p[1]
		crate.call(at, Vector3(4.2, 2.4, 2.8) * s, PLATE)
		crate.call(at + Vector3(0.3, 2.4 * s, 0), Vector3(3.0, 1.7, 2.4) * s, orange)
		crate.call(at + Vector3(-3.6 * s, 0, 1.2), Vector3(2.0, 1.6, 2.0) * s, STEEL)
	# A fuel cart with its tank, and the hose to the pad
	var c := Vector3(18.5, 0, -7)
	_box(k, c + Vector3(0, 0.8, 0), Vector3(2.8, 0.5, 6.0), NAVY)
	for w: Vector3 in [Vector3(-1.2, 0.45, -2), Vector3(1.2, 0.45, -2), Vector3(-1.2, 0.45, 2), Vector3(1.2, 0.45, 2)]:
		k.loft([_wheel(c + w, -0.25), _wheel(c + w, 0.25)], BLACK)
	k.loft([MeshKit.ring(c.z - 1.2, c.x, 2.1, 2.2, 2.2), MeshKit.ring(c.z + 2.8, c.x, 2.1, 2.2, 2.2)], Color(0.72, 0.76, 0.82))
	k.loft([MeshKit.ring(c.z + 0.4, c.x, 2.1, 2.28, 2.28), MeshKit.ring(c.z + 1.0, c.x, 2.1, 2.28, 2.28)], orange)
	_box(k, c + Vector3(0, 1.7, -2.3), Vector3(2.4, 1.6, 1.2), orange)
	_box(k, c + Vector3(0, 2.0, -2.93), Vector3(1.9, 0.7, 0.08), Color(0.10, 0.32, 0.45), true)
	var last := c + Vector3(-1.4, 0.7, 1.0)
	for n in range(1, 13):
		var t := n / 12.0
		var next := (c + Vector3(-1.4, 0.7, 1.0)).lerp(Vector3(3.0, 1.9, 5.5), t) + Vector3(0, -2.2 * sin(t * PI) * 0.5, sin(t * PI) * 3.5)
		next.y = maxf(next.y, 0.14)
		k.beam(last, next, 0.2, BLACK)
		last = next
	_show(k.commit(), self, 1.8, 5.0)


static func _wheel(at: Vector3, x: float) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in 10:
		out.append(at + Vector3(x, cos(TAU * i / 10) * 0.45, sin(TAU * i / 10) * 0.45))
	return out
