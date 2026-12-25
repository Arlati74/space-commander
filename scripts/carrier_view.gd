class_name CarrierView
extends Node3D
## Draws what makes the alien carrier alive: its sections where they are, the bubble, the
## generators and weak spots, the lift engines, and the railgun with its warning. The fires on it
## go through Effects.

const LINE := Color(1.0, 0.22, 0.30)
const BEAM_SECONDS := 1.1
const FALL_SECONDS := 1.6 ## the bubble falling apart
const POWER := Color(0.45, 1.0, 0.95)
const WEAK := Color(1.0, 0.42, 0.16)

var carrier: Carrier
var mission: Mission ## what is going on, or null for a carrier nobody has touched
var parts: Array[Node3D] = [] ## what is drawn of each section
var _bubble := MeshInstance3D.new()
var _shell: ShaderMaterial
var _hits := PackedVector4Array()
var _next_hit := 0
var _fallen := -1.0 ## seconds since the bubble fell, or -1
var _generators: Array[Node3D] = []
var _tethers: Array[MeshInstance3D] = []
var _cores: Array[Node3D] = []
var _fields: Array[ShaderMaterial] = []
var _charge: MeshInstance3D ## light between the rails
var _glare: MeshInstance3D ## and at the muzzle
var _line: MeshInstance3D
var _beam: MeshInstance3D
var _beam_age := 99.0
var _time := 0.0
var _owed := 0.0
var _boom := 0.0
var _burst := [] ## sections whose end has been shown


## `sections` are nodes with the hull of each already in them.
func _init(of: Carrier, sections: Array[Node3D]) -> void:
	carrier = of
	parts = sections
	for node in sections:
		add_child(node)
	_hits.resize(8)
	_hits.fill(Vector4(0, 1, 0, 9))
	_add_bubble()
	_add_generators()
	_add_cores()
	_add_fields()
	_charge = _light(MeshKit.globe(1.0, 1, func(_d: Vector3) -> Color: return Color.WHITE), Carrier.HOT.lerp(Color.WHITE, 0.3))
	_charge.position = Vector3(0, 0, -420)
	_charge.scale = Vector3(7, 9, 215)
	parts[Carrier.BOW].add_child(_charge)
	_glare = MeshInstance3D.new()
	var square := QuadMesh.new()
	square.size = Vector2(2, 2)
	_glare.mesh = square
	_glare.material_override = MapView._material(preload("res://shaders/glare.gdshader"))
	_glare.custom_aabb = AABB(Vector3.ONE * -2.0, Vector3.ONE * 4.0)
	_glare.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_glare)
	_line = ray(LINE)
	_beam = ray(Color(1.0, 0.45, 0.85))
	add_child(_line)
	add_child(_beam)
	reset()


## Everything as it is before a mission.
func reset() -> void:
	_fallen = -1.0
	_beam_age = 99.0
	_burst.clear()
	_hits.fill(Vector4(0, 1, 0, 9))
	_owed = 0.0
	show_time(0.0, 0.0)


static func ray(tint: Color) -> MeshInstance3D:
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	var points := PackedVector3Array()
	var index := PackedInt32Array()
	for n in 25: # in steps, so that the light stays even over a long way
		points.append_array([Vector3(-1, 0, n / 24.0), Vector3(1, 0, n / 24.0)])
		if n < 24:
			index.append_array([n * 2, n * 2 + 1, n * 2 + 2, n * 2 + 1, n * 2 + 3, n * 2 + 2])
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_INDEX] = index
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	mesh.custom_aabb = AABB(Vector3.ONE * -9000.0, Vector3.ONE * 18000.0)
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = MapView._material(preload("res://shaders/ray.gdshader"), {"tint": tint})
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


static func _stretch(node: MeshInstance3D, from: Vector3, to: Vector3, width: float, strength: float, least := 0.0012, dashes := 0.0) -> void:
	var m := node.material_override as ShaderMaterial
	for pair: Array in [["from", from], ["to", to], ["width", width], ["strength", strength], ["least", least], ["dashes", dashes]]:
		m.set_shader_parameter(pair[0], pair[1])


static func _light(mesh: Mesh, color: Color) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	var m := StandardMaterial3D.new()
	m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	m.albedo_color = color
	m.blend_mode = BaseMaterial3D.BLEND_MODE_ADD
	m.cull_mode = BaseMaterial3D.CULL_DISABLED
	node.material_override = m
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


## A glow that is seen from far away.
static func _star(color: Color, size: float, rate := 0.0) -> MeshInstance3D:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -1), Vector2(1, 1), Vector2(-1, -1), Vector2(1, 1), Vector2(-1, 1)]:
		st.set_color(color)
		st.set_uv(corner)
		st.set_uv2(Vector2(size, rate))
		st.add_vertex(Vector3.ZERO)
	var node := MeshInstance3D.new()
	node.mesh = st.commit()
	node.material_override = MapView._material(preload("res://shaders/beacon.gdshader"))
	node.custom_aabb = AABB(Vector3.ONE * -size, Vector3.ONE * size * 2.0)
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	return node


func _add_bubble() -> void:
	var ball := SphereMesh.new()
	ball.radius = 1.0
	ball.height = 2.0
	ball.radial_segments = 64
	ball.rings = 32
	_bubble.mesh = ball
	_shell = MapView._material(preload("res://shaders/carrier_bubble.gdshader"))
	_bubble.material_override = _shell
	_bubble.scale = Carrier.BUBBLE
	_bubble.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	add_child(_bubble)


func _add_generators() -> void:
	for n in Carrier.GENERATORS.size():
		var at := Carrier.GENERATORS[n]
		var node := Node3D.new()
		node.position = at
		var crystal := MeshInstance3D.new()
		var kit := MeshKit.new()
		var r := Part.GENERATOR
		for half: float in [1.0, -1.0]: # a cut stone
			kit.loft([_circle(r, 0.0, 8), _circle(r * 0.35, r * 0.92 * half, 8)], POWER, half < 0.0, true, true)
		crystal.mesh = kit.commit()
		crystal.material_override = Style.hull(0.8, Color.WHITE, 8.0, 2.4)
		crystal.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(crystal)
		node.add_child(_star(POWER, 62.0))
		add_child(node)
		_generators.append(node)
		var tether := ray(POWER)
		add_child(tether)
		_tethers.append(tether)


static func _circle(radius: float, y: float, sides: int) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in sides:
		out.append(Vector3(cos(TAU * i / sides) * radius, y, sin(TAU * i / sides) * radius))
	return out


func _add_cores() -> void:
	for n in Carrier.CORES.size():
		var node := Node3D.new()
		node.position = Carrier.CORES[n]
		var ball := MeshInstance3D.new()
		ball.mesh = MeshKit.globe(Part.CORE * 0.94, 2, func(d: Vector3) -> Color: return WEAK.lerp(Color(1.0, 0.85, 0.4), 0.5 + 0.5 * sin(d.x * 9.0 + d.y * 7.0)))
		var m := StandardMaterial3D.new()
		m.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
		m.vertex_color_use_as_albedo = true
		m.vertex_color_is_srgb = true
		m.albedo_color = Color(1.7, 1.7, 1.7)
		ball.material_override = m
		ball.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.add_child(ball)
		node.add_child(_star(WEAK, 70.0, 0.9))
		add_child(node)
		_cores.append(node)


func _add_fields() -> void:
	for n in Carrier.RINGS.size():
		var at := Carrier.RINGS[n]
		var square := PlaneMesh.new()
		square.size = Vector2.ONE * (Carrier.RING - 18.0) * 2.0
		var node := MeshInstance3D.new()
		node.mesh = square
		var m := MapView._material(preload("res://shaders/lift_field.gdshader"))
		node.material_override = m
		node.position = at
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		parts[Carrier.PORT if at.x < 0.0 else Carrier.STARBOARD].add_child(node)
		_fields.append(m)


# Every frame --------------------------------------------------------------------------------

func show_time(time: float, dt: float) -> void:
	_time += dt
	for i in parts.size():
		var at := carrier.sections[i].pose(time)
		parts[i].visible = at.basis.x.length_squared() > 0.0001
		if parts[i].visible:
			parts[i].transform = at
	var pose := carrier.pose(time)
	_show_bubble(pose, dt)
	for n in _generators.size():
		var alive := mission == null or mission.fighters[mission.pilots + mission.slots + n].is_alive()
		var node := _generators[n]
		node.visible = alive
		_tethers[n].visible = alive
		if alive:
			node.transform = pose * Transform3D(Basis(Vector3.UP, _time * 0.9 + n), Carrier.GENERATORS[n])
			var up := (Carrier.GENERATORS[n] - Carrier.FEET[n]).normalized()
			var from := Carrier.GENERATORS[n]
			_stretch(_tethers[n], pose * from, pose * (from + up * _to_bubble(from, up)), 2.2, 0.55 + 0.2 * sin(_time * 9.0 + n * 2.0))
	for n in _cores.size():
		var open := mission != null and not mission.shield_up and carrier.is_whole(Carrier.CORE_ON[n])
		_cores[n].visible = open
		if open:
			_cores[n].transform = pose * Transform3D(Basis(Vector3.UP, _time).scaled(Vector3.ONE * (1.0 + 0.05 * sin(_time * 8.0 + n))), Carrier.CORES[n])
	_show_rail(pose, dt)


## Metres from a place inside to the bubble.
static func _to_bubble(from: Vector3, way: Vector3) -> float:
	var a := from / Carrier.BUBBLE
	var b := way / Carrier.BUBBLE
	var half := a.dot(b)
	return (-half + sqrt(half * half - b.length_squared() * (a.length_squared() - 1.0))) / b.length_squared()


func _show_bubble(pose: Transform3D, dt: float) -> void:
	_bubble.transform = Transform3D(pose.basis.scaled_local(Carrier.BUBBLE), pose.origin)
	for i in _hits.size():
		_hits[i].w += dt
	if mission and not mission.shield_up:
		_fallen = maxf(_fallen, 0.0) + dt
	_bubble.visible = _fallen < FALL_SECONDS
	if _bubble.visible:
		_shell.set_shader_parameter("hits", _hits)
		_shell.set_shader_parameter("power", mission.generators_left() / 6.0 if mission and _fallen < 0.0 else 1.0)
		_shell.set_shader_parameter("gone", clampf(_fallen / FALL_SECONDS, 0.0, 1.0))


func _show_rail(pose: Transform3D, dt: float) -> void:
	_beam_age += dt
	var full: float = mission.level.charge if mission else 1.0
	var left := 0.0
	if mission and carrier.is_whole(Carrier.BOW):
		match mission.rail:
			Mission.Rail.CHARGING: left = 1.0 - (mission.rail_left + mission.level.lock) / full
			Mission.Rail.LOCKED: left = 1.0 - mission.rail_left / full
	left = clampf(left, 0.0, 1.0)
	var after := clampf(1.0 - _beam_age / 0.7, 0.0, 1.0)
	_charge.visible = left > 0.0 or after > 0.0
	_charge.material_override.albedo_color = Carrier.HOT.lerp(Color.WHITE, 0.3 + 0.5 * maxf(left * left, after)) * maxf(left * 0.8, after)
	var muzzle := pose * Carrier.MUZZLE
	_glare.visible = _charge.visible
	_glare.position = muzzle
	_glare.scale = Vector3.ONE * maxf(20.0 + 130.0 * left * left + 6.0 * sin(_time * 40.0) * left, 260.0 * after)
	_glare.material_override.set_shader_parameter("strength", maxf(left, after))
	_line.visible = mission != null and mission.rail != Mission.Rail.COOLING and carrier.is_whole(Carrier.BOW)
	if _line.visible:
		var locked := mission.rail == Mission.Rail.LOCKED
		var end := muzzle + mission.rail_aim * mission.arena.solids.ray(muzzle, mission.rail_aim, Mission.RANGE)
		_stretch(_line, muzzle, end, 1.6 if locked else 0.7, (1.0 if locked and fmod(_time, 0.16) < 0.1 else 0.5) if locked else 0.45, 0.0020 if locked else 0.0011, 0.0 if locked else 60.0)
	_beam.visible = _beam_age < BEAM_SECONDS
	if _beam.visible:
		var t := _beam_age / BEAM_SECONDS
		var m := _beam.material_override as ShaderMaterial
		m.set_shader_parameter("width", 26.0 * pow(1.0 - t, 1.5) + 1.0)
		m.set_shader_parameter("strength", 2.2 * (1.0 - t))


func fire_beam(from: Vector3, to: Vector3) -> void:
	_beam_age = 0.0
	_stretch(_beam, from, to, 26.0, 2.2, 0.004)


## A shot was stopped by the bubble.
func ripple(at: Vector3, time: float) -> void:
	var place := (carrier.pose(time).affine_inverse() * at / Carrier.BUBBLE).normalized()
	_hits[_next_hit] = Vector4(place.x, place.y, place.z, 0.0)
	_next_hit = (_next_hit + 1) % _hits.size()


# Fires ----------------------------------------------------------------------------------------

## Fire and explosions wherever it is broken. `heard` plays a sound: (id, place, pitch).
func burn(effects: Effects, time: float, dt: float, heard: Callable) -> void:
	if mission == null:
		return
	_owed += dt * 26.0
	_boom -= dt
	var pose := carrier.pose(time)
	for i in 5:
		var helm := carrier.helm
		if carrier.is_whole(i):
			continue
		var section := carrier.sections[i]
		var at := section.pose(time)
		if at.basis.x.length_squared() < 0.0001:
			if not i in _burst:
				_burst.append(i)
				var last := section.pose(helm.burnt[i] - 0.02) * section.hub
				for n in 4:
					effects.blast(last + Vector3(randfn(0, 1), randfn(0, 0.5), randfn(0, 1)) * section.reach * (0.0 if n == 0 else 0.35), Vector3.ZERO, 46.0 if n == 0 else 26.0)
				heard.call("explosion", last, 0.5)
				heard.call("rumble", last, 1.0)
			continue
		if _owed >= 1.0 and not effects.blaze.is_busy():
			for n in 2:
				_puff(effects, at * _somewhere(section), at.basis * section.push * 20.0, randf_range(16.0, 34.0))
		if _boom <= 0.0:
			_boom = randf_range(0.25, 0.7) * (0.6 if i <= Carrier.STERN else 1.0)
			var spot := at * _somewhere(section)
			effects.blast(spot, at.basis * section.push * 20.0, randf_range(9.0, 18.0))
			heard.call("explosion", spot, randf_range(0.6, 0.9))
	if _owed >= 1.0:
		_owed = fmod(_owed, 1.0)
		if carrier.is_whole(Carrier.STERN) and not effects.blaze.is_busy(): # where something is torn off
			for stump: Array in [[Carrier.PORT, Vector3(-104, 0, -150)], [Carrier.PORT, Vector3(-116, 0, 205)], [Carrier.STARBOARD, Vector3(104, 0, -150)], [Carrier.STARBOARD, Vector3(116, 0, 205)], [Carrier.TOWER, Vector3(66, 54, 150)]]:
				if not carrier.is_whole(stump[0]) and randf() < 0.35:
					_puff(effects, pose * (stump[1] + Vector3(randfn(0, 5), randfn(0, 5), randfn(0, 12))), pose.basis * Vector3(signf(stump[1].x) * 12.0, 14.0, 0), randf_range(9.0, 19.0))


static func _puff(effects: Effects, at: Vector3, velocity: Vector3, size: float) -> void:
	var puff := effects.blaze.add(at, velocity + Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 8.0, size, randf_range(1.0, 2.2), randf_range(0.7, 0.95), Effects._soot())
	puff.drag = 0.8


static func _somewhere(section: Carrier.Section) -> Vector3:
	var piece: Piece = section.solids.pieces[randi() % section.solids.pieces.size()]
	var face: PackedVector3Array = piece.faces[randi() % piece.faces.size()]
	return piece.middle.lerp(face[randi() % face.size()], randf_range(0.6, 1.0))
