class_name ImpactView
extends Node3D
## Shows the asteroid of the Cretaceous: first a light in the sky, then a burning mountain that
## passes overhead, the cloud and the wall of dust it raises, and air full of ash.

const OFF := 8000.0 ## metres from the camera to things in the sky
const ASH := Color("9a5f3d") ## the air right after it struck
const LATER := Color("6e5b52") ## and when the fires have died down
const DUST := Color("a8693f") ## in the middle of it

var _view: SurfaceView
var _land: Cretaceous
var _rock: MeshInstance3D
var _tail: MeshInstance3D
var _glow: MeshInstance3D
var _cloud: MeshInstance3D
var _wall: MeshInstance3D
var _flakes: MeshInstance3D
var _showers: Array[MeshInstance3D] = []
var _haze: Color
var _begin: float
var _end: float
var _ambient: Color
var _lamp := 1.0
var _sunlight := {} ## material -> the light it had
var _water := {} ## the same for the colours of the water, by name
var _calm := false


func _init(view: SurfaceView, land: Cretaceous) -> void:
	_view = view
	_land = land
	_haze = view.environment.fog_light_color
	_begin = view.environment.fog_depth_begin
	_end = view.environment.fog_depth_end
	_ambient = view.environment.ambient_light_color
	_lamp = view._sun_lamp.light_energy
	for m: ShaderMaterial in [view._ground_material, view._paint_material, view._scenery_material, view._water_material]:
		var light: Variant = m.get_shader_parameter("sun_light")
		if light != null:
			_sunlight[m] = light
	for name: String in ["sky_light", "horizon", "zenith", "tone", "deep"]:
		_water[name] = view._water_material.get_shader_parameter(name)
	view._paint_material.set_shader_parameter("scorch", 0.62) # so that animals keep some of their colour
	var stone := SurfaceView._material(load("res://shaders/asteroid.gdshader"), {"sun": view._sun, "haze": _haze})
	_rock = view._show(MeshKit.smooth_rock(9, 3, 0.8) if Style.realistic else MeshKit.rock(9, 2, 0.8), stone, view._far)
	_tail = view._show(_cone(), SurfaceView._material(load("res://shaders/meteor_tail.gdshader")), view._far)
	_glow = view._show(_square(), SurfaceView._material(load("res://shaders/glare_disc.gdshader")), view._far)
	for n in 7:
		_showers.append(view._show(_cone(), SurfaceView._material(load("res://shaders/meteor_tail.gdshader"), {"strength": 0.8}), view._far))
	_cloud = view._show(_mushroom(), SurfaceView._material(load("res://shaders/asteroid.gdshader"), {"sun": view._sun, "cloud": 1.0}), view._far)
	_wall = view._show(_grid(), SurfaceView._material(load("res://shaders/blast_wall.gdshader"), {"chunky": 0.0 if Style.realistic else 1.0}), self)
	_flakes = view._show(_specks(), SurfaceView._material(load("res://shaders/ash_flakes.gdshader")), self)
	for node: Node3D in [_rock, _tail, _glow, _cloud, _wall, _flakes] + _showers:
		node.visible = false


func follow(eye: Vector3) -> void:
	var now := _land.impact
	var coming := now.phase == Impact.Phase.COMING
	var since := now.time if now.phase == Impact.Phase.CHASE else now.time + Impact.SECONDS[Impact.Phase.CHASE] if now.phase == Impact.Phase.ASH else INF
	_rock.visible = coming
	_tail.visible = coming
	if coming:
		_fall(now)
	_glow.visible = coming or since < 3.0
	if since < 3.0: # the flash where it struck
		var toward := (now.centre - _land.shift() - eye) * Vector3(1, 0, 1)
		_place_glow(toward.normalized() * OFF, 7000.0 * (1.0 - since / 3.0) + 500.0, 1.0 - since / 3.0)
	_shower(now)
	_rise(now, since, eye)
	var burning := now.burnt > 0.0 and now.radius > 0.0
	_wall.visible = burning and now.wall > 0.01
	var centre := Vector2(now.centre.x - _land.shift().x, now.centre.z - _land.shift().z)
	if _wall.visible:
		var m: ShaderMaterial = _wall.material_override
		var way := Vector2(eye.x, eye.z) - centre
		m.set_shader_parameter("centre", centre)
		m.set_shader_parameter("radius", now.radius)
		m.set_shader_parameter("facing", way.angle())
		m.set_shader_parameter("span", minf(6500.0 / maxf(now.radius, 1.0), 2.8))
		m.set_shader_parameter("strength", now.wall)
	_flakes.visible = now.gloom > 0.05
	if _flakes.visible:
		var m: ShaderMaterial = _flakes.material_override
		m.set_shader_parameter("eye", eye)
		m.set_shader_parameter("amount", now.gloom)
		m.set_shader_parameter("hot", clampf(1.3 - maxf(now.time, 0.0) / 18.0, 0.15, 1.0) if now.phase == Impact.Phase.ASH else 1.0 if now.phase == Impact.Phase.CHASE else 0.1)
	if not burning and now.gloom <= 0.0 and now.shelter <= 0.0:
		if not _calm:
			_calm = true
			_air(0.0, 0.0, _haze)
			_burn(Vector4.ZERO)
		return
	_calm = false
	var ash := ASH
	if now.phase == Impact.Phase.ASH:
		ash = ASH.lerp(LATER, smoothstep(3.0, 20.0, now.time))
	elif now.phase == Impact.Phase.REGROWTH:
		ash = LATER
	_air(now.gloom, smoothstep(0.0, 1.2, now.shelter), ash)
	_burn(Vector4(centre.x, centre.y, now.radius, now.burnt) if burning else Vector4.ZERO)


## Colours the air, the sky and the light. `dusty` is 1 in the middle of the blast.
func _air(gloom: float, dusty: float, ash: Color) -> void:
	var from := _haze.srgb_to_linear()
	var haze := from.lerp(ash.srgb_to_linear(), gloom * 0.92)
	var env := _view.environment
	env.fog_light_color = haze.lerp(DUST.srgb_to_linear(), dusty).linear_to_srgb()
	env.background_color = env.fog_light_color
	env.fog_depth_begin = lerpf(lerpf(_begin, 120.0, gloom), 0.0, dusty)
	env.fog_depth_end = lerpf(lerpf(_end, 3700.0, gloom), 620.0, dusty)
	env.ambient_light_color = _ambient.lerp(Color("80685e"), gloom * 0.7)
	var hidden := maxf(gloom * 0.92, dusty)
	_view._dome.set_shader_parameter("gloom", hidden)
	_view._dome.set_shader_parameter("ash", ash.srgb_to_linear().lerp(DUST.srgb_to_linear(), dusty).linear_to_srgb())
	_view._sun_lamp.light_energy = _lamp * (1.0 - 0.6 * gloom)
	for m: ShaderMaterial in _sunlight:
		var light: Color = _sunlight[m]
		m.set_shader_parameter("sun_light", light.lerp(Color("a8603c"), gloom * 0.75))
	for name: String in _water: # it mirrors the dark sky, with ash in it
		var clear: Color = _water[name]
		var foul := ash.darkened(0.25) if name in ["horizon", "zenith"] else Color("5b5a55") if name == "sky_light" else Color("5a5148")
		_view._water_material.set_shader_parameter(name, clear.lerp(foul, gloom * 0.85))


func _burn(where: Vector4) -> void:
	for m: ShaderMaterial in [_view._ground_material, _view._paint_material, _view._scenery_material]:
		m.set_shader_parameter("blast", where)


func _fall(now: Impact) -> void:
	var way := now.way()
	var wide := tan(now.size()) * OFF
	var from := (now.ahead * 0.35 + Vector3.UP * 0.75 + now.ahead.cross(Vector3.UP) * 0.62).normalized() # from the side, so that its tail shows
	_rock.position = way * OFF
	_rock.basis = Basis(Vector3(0.4, 0.7, 0.2).normalized(), now.time * 0.35).scaled(Vector3.ONE * wide)
	var m: ShaderMaterial = _rock.material_override
	m.set_shader_parameter("toward", -from)
	m.set_shader_parameter("veil", 0.55 * (1.0 - smoothstep(4.0, 20.0, now.time)))
	_aim(_tail, way * OFF - from * wide * 0.7, from, wide * 1.35, wide * 9.0 + 1500.0)
	(_tail.material_override as ShaderMaterial).set_shader_parameter("strength", smoothstep(0.0, 6.0, now.time) * 1.3)
	_place_glow(way * OFF * 1.05, wide * 3.2 + 250.0, smoothstep(0.0, 3.0, now.time) * 0.55)


## Smaller pieces that come down far away, before it and after it.
func _shower(now: Impact) -> void:
	var many := now.phase == Impact.Phase.COMING and now.time > 8.0 or now.phase == Impact.Phase.CHASE or now.phase == Impact.Phase.ASH and now.time < 14.0
	for n in _showers.size():
		var beat := now.time / (2.2 + n * 0.37) + n * 0.41
		var t := fposmod(beat, 1.0)
		var turn := n * 2.4 + floorf(beat) * 1.7
		var node := _showers[n]
		node.visible = many
		if not many:
			continue
		var level := now.ahead.rotated(Vector3.UP, sin(turn) * 1.3)
		var from := (now.ahead * 0.5 + Vector3.UP).normalized()
		var at := (level * 0.95 + Vector3.UP * lerpf(0.62, -0.05, t) + now.ahead.cross(Vector3.UP) * (1.0 - t) * 0.12) * OFF
		_aim(node, at, from, 34.0 + n % 3 * 16.0, 1300.0 * smoothstep(0.0, 0.2, t))


func _rise(now: Impact, since: float, eye: Vector3) -> void:
	var left := 1.0 - now.time / Impact.SECONDS[now.phase] if now.phase == Impact.Phase.REGROWTH else 1.0 if since < INF else 0.0
	_cloud.visible = left > 0.0 and (since > 0.4)
	if not _cloud.visible:
		return
	var toward := (now.centre - _land.shift() - eye) * Vector3(1, 0, 1)
	_cloud.position = toward.normalized() * OFF + Vector3(0, -350, 0)
	_cloud.scale = Vector3.ONE * (5200.0 * (1.0 - exp(-since / 7.0)) if since < INF else 5200.0)
	var m: ShaderMaterial = _cloud.material_override
	m.set_shader_parameter("haze", _view.environment.fog_light_color)
	m.set_shader_parameter("veil", 1.0 - 0.62 * smoothstep(0.0, 0.5, left))


func _place_glow(at: Vector3, wide: float, strength: float) -> void:
	_glow.position = at
	_glow.basis = Basis.looking_at(at.normalized(), Vector3.UP if absf(at.normalized().y) < 0.98 else Vector3.RIGHT).scaled(Vector3.ONE * maxf(wide, 1.0))
	(_glow.material_override as ShaderMaterial).set_shader_parameter("strength", strength)


## Turns a cone so that it runs from `head` toward `way`.
static func _aim(node: Node3D, head: Vector3, way: Vector3, wide: float, long: float) -> void:
	var side := way.cross(Vector3.UP if absf(way.y) < 0.95 else Vector3.RIGHT).normalized()
	node.transform = Transform3D(Basis(side * wide, way * maxf(long, 1.0), side.cross(way) * wide), head)


# Meshes --------------------------------------------------------------------------------------------

## One wide and one long, widest a little behind its head.
static func _cone() -> ArrayMesh:
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	const SIDES := 16
	var rings := [[-0.03, 0.05], [0.0, 0.75], [0.06, 1.0], [0.3, 0.72], [0.65, 0.35], [1.0, 0.02]]
	for r in rings.size() - 1:
		for n in SIDES:
			for c: Vector2i in [Vector2i(0, 0), Vector2i(1, 0), Vector2i(0, 1), Vector2i(1, 0), Vector2i(1, 1), Vector2i(0, 1)]:
				var ring: Array = rings[r + c.y]
				var a := TAU * (n + c.x) / SIDES
				kit.set_uv(Vector2(float(n + c.x) / SIDES, maxf(ring[0], 0.0)))
				kit.set_normal(Vector3(cos(a), 0, sin(a)))
				kit.add_vertex(Vector3(cos(a) * ring[1], ring[0], sin(a) * ring[1]))
	return kit.commit()


static func _square() -> QuadMesh:
	var mesh := QuadMesh.new()
	mesh.size = Vector2(2, 2)
	return mesh


## Stands on the ground and is one unit high.
static func _mushroom() -> ArrayMesh:
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	var balls: Array[Vector4] = []
	for n in 6:
		balls.append(Vector4(sin(n * 2.0) * 0.02, n * 0.115, cos(n * 2.6) * 0.02, 0.135 - n * 0.008))
	for n in 9:
		var a := TAU * n / 9.0
		balls.append(Vector4(cos(a) * 0.25, 0.75 + 0.03 * sin(n * 2.2), sin(a) * 0.25, 0.15 + 0.02 * sin(n * 3.0)))
	balls.append(Vector4(0, 0.84, 0, 0.22))
	for n in 7:
		var a := TAU * n / 7.0
		balls.append(Vector4(cos(a) * 0.22, 0.02, sin(a) * 0.22, 0.12))
	var noise := FastNoiseLite.new()
	noise.frequency = 5.0
	var list := MeshKit.ico(3 if Style.realistic else 1)
	for ball in balls:
		var middle := Vector3(ball.x, ball.y, ball.z)
		for i in range(0, list.size(), 3):
			var corners: Array[Vector3] = []
			for k in 3:
				var p := middle + list[i + k] * ball.w
				corners.append(p + list[i + k] * noise.get_noise_3dv(p * 1.5) * ball.w * 0.55)
			var flat := (corners[2] - corners[0]).cross(corners[1] - corners[0]).normalized()
			for k in 3:
				kit.set_normal(list[i + k] if Style.realistic else flat)
				kit.add_vertex(corners[k])
	return kit.commit()


static func _grid() -> ArrayMesh:
	const ALONG := 72
	const UP := 14
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	for y in UP + 1:
		for x in ALONG + 1:
			kit.set_uv(Vector2(float(x) / ALONG, float(y) / UP))
			kit.add_vertex(Vector3(x, y, 0))
	for y in UP:
		for x in ALONG:
			var a := y * (ALONG + 1) + x
			for i: int in [a, a + 1, a + ALONG + 1, a + 1, a + ALONG + 2, a + ALONG + 1]:
				kit.add_index(i)
	var mesh := kit.commit()
	mesh.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	return mesh


## Loose flakes in a box that its shader wraps around the camera.
static func _specks() -> ArrayMesh:
	var rng := RandomNumberGenerator.new()
	rng.seed = 4
	var kit := SurfaceTool.new()
	kit.begin(Mesh.PRIMITIVE_TRIANGLES)
	for n in 420:
		var at := Vector3(rng.randf(), rng.randf(), rng.randf())
		var kind := rng.randf()
		for corner: Vector2 in [Vector2(-1, -1), Vector2(1, -0.6), Vector2(0, 1)]:
			kit.set_color(Color(at.x, at.y, at.z, kind))
			kit.set_uv(corner)
			kit.add_vertex(at)
	var mesh := kit.commit()
	mesh.custom_aabb = AABB(Vector3.ONE * -20000.0, Vector3.ONE * 40000.0)
	return mesh
