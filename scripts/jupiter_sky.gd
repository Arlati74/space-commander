class_name JupiterSky
extends Node3D
## Jupiter below, with its moons: the far sky of its mission. The camera is always in the
## middle, so only the side of the planet that faces it is ever built.

const RADIUS := 6400.0
const AWAY := 8000.0 ## from the camera to the middle of the planet
const HORIZON := deg_to_rad(-4.0) ## height of the horizon straight ahead
const SPOT_BELOW := deg_to_rad(-26.0) ## height at which the Great Red Spot is seen
const SPOT_SIZE := Vector2(0.150, 0.088) ## half of it, in radians on the planet
const LEAN := 0.16 ## of the bands
const REACH := 0.80 ## how far the built part goes from its middle, in radians
const NORTH := 0.9 ## the latitude where the band colours end, also in the shader
const FLASH_EVERY := 0.6 ## seconds; never more than two a second

## Bands from far south to far north: latitude in degrees, colour, how wild its clouds are.
const BANDS: Array[Array] = [
	[-52.0, "7d685a", 0.5], [-38.0, "93765f", 0.5], [-34.0, "dcc8a8", 0.3], [-30.0, "b58362", 0.7], [-26.5, "f3e6cc", 0.2],
	[-22.0, "a3694a", 1.0], [-18.0, "bd8058", 1.0], [-14.5, "ecd3a8", 0.4], [-10.5, "faf1de", 0.15], [-7.0, "e6c79c", 0.5],
	[-4.0, "ab6e4e", 0.9], [0.5, "925a3e", 1.0], [4.5, "b87a52", 0.9], [7.6, "e3bd8e", 0.4], [10.0, "f8ecd4", 0.15], [12.6, "e8cda2", 0.4],
	[14.6, "b77a55", 0.8], [17.0, "96593c", 0.9], [19.4, "f6e9cf", 0.2], [22.0, "e4c69c", 0.3], [24.0, "ab7150", 0.8], [26.3, "f1e0c2", 0.2],
	[28.5, "b98458", 0.5], [30.5, "e0c8a4", 0.3], [33.0, "93694f", 0.5], [38.0, "7d6353", 0.4], [52.0, "655248", 0.4],
]
## Places as (right, up) in degrees seen from the start, radius in degrees, then colours: low, high, marks.
const MOONS := {
	"io": [Vector2(-25, 10), 4.0, "dca238", "f7e68a", "a03a16", 0.9, 0.0],
	"europa": [Vector2(17, 16), 1.7, "cbbfae", "f7f4ec", "9a5a3a", 0.0, 0.8],
	"ganymede": [Vector2(35, 5), 1.2, "6d6058", "b8aa98", "e9e2d6", 0.5, 0.0],
	"callisto": [Vector2(-88, 14), 1.1, "3f3833", "77695c", "d8cdbd", 0.4, 0.0],
}

var anger := 0.0 ## 0 asleep, 1 waking up; changes are eased
var _shown := 0.0 ## the anger to be seen
var _time := -1000.0
var _clock := 0.0
var _materials: Array[ShaderMaterial] = [] ## of the planet


static func light() -> Color:
	return Color(1.0, 0.93, 0.83)


static func toward_sun() -> Vector3:
	return Vector3(-0.80, 0.42, 0.42).normalized()


## The way from the camera to the middle of the Great Red Spot.
static func toward_point() -> Vector3:
	return Vector3(0, sin(SPOT_BELOW), -cos(SPOT_BELOW))


func _init() -> void:
	var down := HORIZON - asin(RADIUS / AWAY)
	var middle := Vector3(0, sin(down), -cos(down)) * AWAY
	var face := -middle.normalized()
	var planet := Node3D.new()
	planet.position = middle
	planet.basis = Basis(face, LEAN) * Basis(Vector3.RIGHT, face.cross(Vector3.RIGHT), face)
	add_child(planet)

	# The spot, as (east, north)
	var way := toward_point()
	var along := way.dot(middle)
	var hit := way * (along - sqrt(along * along - AWAY * AWAY + RADIUS * RADIUS)) - middle
	var spot := _place(planet.basis.inverse() * hit)
	var common := {"spot": spot, "spot_size": SPOT_SIZE, "sun": planet.basis.inverse() * toward_sun(), "sun_light": light(),
		"bands": _band_colors(spot.y), "shade": Vector4(-0.33, spot.y + 0.10, 0.030, 0)}
	if Style.realistic:
		var clouds := _material(load("res://shaders/real_jupiter.gdshader"), common)
		clouds.set_shader_parameter("noise", Style.texture("noise"))
		_show(_smooth_ground(), clouds, planet)
	else:
		_show(_facets(), _material(load("res://shaders/jupiter.gdshader"), common), planet)
		var storms := _material(load("res://shaders/jupiter_storm.gdshader"), common)
		storms.set_shader_parameter("radius", RADIUS)
		storms.render_priority = Material.RENDER_PRIORITY_MIN + 2
		_show(_storms(spot), storms, planet)
	_add_air(middle)
	_add_ring(middle)
	for id: String in MOONS:
		_add_moon(MOONS[id])
	show_time(0.0)


func show_time(time: float) -> void:
	var dt := time - _time
	_time = time
	if absf(dt) > 1.0: # not simply the next picture
		_shown = anger
		_clock = time * (1.0 + 2.5 * _shown)
	else:
		_shown = lerpf(_shown, anger, 1.0 - exp(-1.2 * maxf(dt, 0.0)))
		_clock += dt * (1.0 + 2.5 * _shown)
	var flashes := PackedVector4Array()
	for back in 3:
		flashes.append(_flash(floori(time / FLASH_EVERY) - back))
	for material in _materials:
		material.set_shader_parameter("clock", _clock)
		material.set_shader_parameter("anger", _shown)
		material.set_shader_parameter("flashes", flashes)


## Lightning number `n`: a soft light in the clouds that is gone in a second.
func _flash(n: int) -> Vector4:
	var rng := RandomNumberGenerator.new()
	rng.seed = hash(n)
	var place := Vector2(rng.randf_range(-0.40, 0.45), rng.randf_range(-0.12, 0.48))
	var reach := rng.randf_range(0.04, 0.09)
	var age := _time - n * FLASH_EVERY
	return Vector4(place.x, place.y, reach, _shown * rng.randf_range(0.9, 1.6) * smoothstep(0.0, 0.12, age) * exp(-3.5 * maxf(age - 0.12, 0.0)))


static func _point(at: Vector2) -> Vector3:
	return Vector3(sin(at.x) * cos(at.y), sin(at.y), cos(at.x) * cos(at.y))


static func _place(out: Vector3) -> Vector2:
	out = out.normalized()
	return Vector2(atan2(out.x, out.z), asin(out.y))


func _material(shader: Shader, values: Dictionary) -> ShaderMaterial:
	var material := MapView._material(shader, values)
	_materials.append(material)
	return material


func _show(mesh: Mesh, material: Material, parent: Node3D) -> MeshInstance3D:
	var node := MeshInstance3D.new()
	node.mesh = mesh
	node.material_override = material
	node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
	parent.add_child(node)
	return node


## The colours of BANDS by latitude: hard edges between flat facets, soft ones between clouds.
func _band_colors(spot_at: float) -> ImageTexture:
	var picture := Image.create_empty(512, 1, false, Image.FORMAT_RGBA8)
	for x in 512:
		var at := rad_to_deg(((x + 0.5) / 256.0 - 1.0) * NORTH - spot_at) + 10.0 # the spot lies in the pale band at 10
		var n := 0
		while n < BANDS.size() - 2 and BANDS[n + 1][0] < at:
			n += 1
		var t := clampf(inverse_lerp(BANDS[n][0], BANDS[n + 1][0], at), 0.0, 1.0)
		t = smoothstep(0.2, 0.8, t) if Style.realistic else smoothstep(0.42, 0.58, t)
		var color := Color(BANDS[n][1]).srgb_to_linear().lerp(Color(BANDS[n + 1][1]).srgb_to_linear(), t)
		color.a = lerpf(BANDS[n][2], BANDS[n + 1][2], t)
		picture.set_pixel(x, 0, color)
	return ImageTexture.create_from_image(picture)


func _smooth_ground() -> ArrayMesh:
	const STEPS := 64
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var places := PackedVector2Array()
	var corners := PackedInt32Array()
	for j in STEPS + 1:
		for i in STEPS + 1:
			var at := (Vector2(i, j) / STEPS * 2.0 - Vector2.ONE) * REACH
			points.append(_point(at) * RADIUS)
			normals.append(_point(at))
			places.append(at)
			if i < STEPS and j < STEPS:
				var a := j * (STEPS + 1) + i
				var b := a + STEPS + 1
				corners.append_array([a, b, b + 1, a, b + 1, a + 1])
	var arrays := []
	arrays.resize(Mesh.ARRAY_MAX)
	arrays[Mesh.ARRAY_VERTEX] = points
	arrays[Mesh.ARRAY_NORMAL] = normals
	arrays[Mesh.ARRAY_TEX_UV] = places
	arrays[Mesh.ARRAY_INDEX] = corners
	var mesh := ArrayMesh.new()
	mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
	return mesh


## Rows of triangles along the bands, a little uneven so that each catches its own light.
func _facets() -> ArrayMesh:
	const STEP := 0.034
	var rng := RandomNumberGenerator.new()
	rng.seed = 2011
	var count := ceili(REACH / STEP)
	var places := {}
	var points := {}
	for j in range(-count, count + 1):
		for i in range(-count, count + 2):
			var at := Vector2((i + (0.5 if j % 2 else 0.0)) * STEP * 1.15, j * STEP)
			at += Vector2(rng.randf_range(-0.16, 0.16), rng.randf_range(-0.10, 0.10)) * STEP
			places[Vector2i(i, j)] = at
			points[Vector2i(i, j)] = _point(at) * RADIUS * (1.0 + rng.randf_range(-0.0011, 0.0011))
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	for j in range(-count, count):
		var shift := 1 if j % 2 else 0
		for i in range(-count, count):
			var a := Vector2i(i, j)
			var b := Vector2i(i + 1, j)
			var c := Vector2i(i + shift, j + 1)
			for three: Array in [[a, c, b], [c, c + Vector2i.RIGHT, b]]:
				if three.any(func(k: Vector2i) -> bool: return not points.has(k)):
					continue
				var p: Array = three.map(func(k: Vector2i) -> Vector3: return points[k])
				var middle: Vector2 = (places[three[0]] + places[three[1]] + places[three[2]]) / 3.0
				middle.y = lerpf((j + 0.5) * STEP, middle.y, 0.25) # nearly one colour in a row
				st.set_normal((p[2] - p[0]).cross(p[1] - p[0]).normalized())
				st.set_uv(middle)
				st.set_color(Color(0.5 * rng.randf_range(0.95, 1.05), 0, 0))
				for q: Vector3 in p:
					st.add_vertex(q)
	return st.commit()


## The Great Red Spot and the white ovals, from the outside in.
func _storms(spot: Vector2) -> ArrayMesh:
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	st.set_custom_format(0, SurfaceTool.CUSTOM_RGBA_FLOAT)
	var rng := RandomNumberGenerator.new()
	rng.seed = 7
	var layers: Array[Array] = [[1.10, "f6e8cc", 22], [0.98, "d98e55", 24], [0.86, "c5572c", 22], [0.70, "ab3a1e", 20], [0.53, "8f2a18", 16], [0.35, "741d14", 12], [0.17, "541010", 8]]
	for n in layers.size():
		var inner: float = layers[n + 1][0] * 0.92 if n + 1 < layers.size() else 0.0
		_disc(st, rng, spot, SPOT_SIZE, layers[n][0], inner, Color(layers[n][1] as String), layers[n][2], 0.020 + 0.012 * n, 0.0 if n == 0 else 1.0)
	for at: Array in [[-0.36, -0.115, 0.034], [-0.24, -0.120, 0.026], [0.31, -0.118, 0.030], [0.43, -0.112, 0.022], [0.30, 0.155, 0.024], [0.38, 0.160, 0.018], [-0.30, 0.225, 0.020], [0.12, 0.262, 0.018], [0.05, -0.33, 0.034], [-0.16, -0.325, 0.026]]:
		var place := spot + Vector2(at[0], at[1])
		var size := Vector2(1.5, 1.0) * (at[2] as float)
		_disc(st, rng, place, size, 1.0, 0.6, Color("d8b183"), 12, 0.03, 0.0)
		_disc(st, rng, place, size, 0.74, 0.0, Color("fbf2de"), 10, 0.05, 0.0)
	return st.commit()


func _disc(st: SurfaceTool, rng: RandomNumberGenerator, middle: Vector2, size: Vector2, outer: float, inner: float, color: Color, sides: int, speed: float, heat: float) -> void:
	st.set_uv2(middle)
	st.set_custom(0, Color(size.x, size.y, speed, heat))
	for i in sides:
		var a := TAU * i / sides
		var b := TAU * (i + 1) / sides
		var half := (a + b) * 0.5
		var faces := [[Vector2(a, outer), Vector2(b, outer), Vector2(half, inner)]]
		if inner > 0.0:
			faces.append([Vector2(b, outer), Vector2(b + b - half, inner), Vector2(half, inner)])
		for corners: Array in faces:
			var bright := rng.randf_range(0.90, 1.08)
			var arm := snappedf(0.5 + 0.5 * sin(half * 2.0 + outer * 9.0), 0.5) # what glows first
			st.set_color(Color(color.r * bright, color.g * bright, color.b * bright, arm))
			for corner: Vector2 in corners:
				st.set_uv(corner)
				st.add_vertex(_point(middle + Vector2(cos(corner.x), sin(corner.x)) * corner.y * size) * RADIUS)


## A thin glow just above the horizon, where the sun reaches it.
func _add_air(middle: Vector3) -> void:
	var toward := middle.normalized()
	var limb := asin(RADIUS / AWAY)
	var steps: Array = [[-0.004, 0.0], [0.0, 0.85], [0.006, 0.36], [0.018, 0.12], [0.05, 0.0]]
	var paint := func(side: Vector3, share: float) -> Color:
		var day := smoothstep(-0.30, 0.55, (side * cos(limb) - toward * sin(limb)).dot(toward_sun()))
		return Color(1.0, 0.66, 0.42).lerp(Color(0.75, 0.80, 0.95), 1.0 - share) * Color(1, 1, 1, share * day)
	_add_circle(toward, limb, steps, paint, 8000.0)


## Jupiter's own ring, hardly there.
func _add_ring(middle: Vector3) -> void:
	var toward := (middle.normalized() + Vector3(0.10, 0.05, 0)).normalized()
	var steps: Array = [[0.0, 0.0], [0.002, 0.16], [0.006, 0.05], [0.008, 0.20], [0.016, 0.26], [0.0165, 0.04], [0.018, 0.04], [0.0185, 0.13], [0.026, 0.0]]
	var paint := func(side: Vector3, share: float) -> Color:
		return Color(0.86, 0.72, 0.58, share * smoothstep(1.0, 0.2, side.x) * (0.35 + 0.65 * smoothstep(0.9, -0.6, side.x)))
	_add_circle(toward, asin(RADIUS / AWAY) + 0.17, steps, paint, 8700.0)


## A band of light in the sky around a direction. `steps` are [angle further out, share of light].
func _add_circle(toward: Vector3, wide: float, steps: Array, paint: Callable, away: float) -> void:
	const SIDES := 180
	var st := SurfaceTool.new()
	st.begin(Mesh.PRIMITIVE_TRIANGLES)
	var right := toward.cross(Vector3.UP).normalized()
	var up := right.cross(toward)
	for n in steps.size() - 1:
		for i in SIDES:
			for corner: Array in [[i, n], [i + 1, n], [i + 1, n + 1], [i, n], [i + 1, n + 1], [i, n + 1]]:
				var side := right * cos(TAU * corner[0] / SIDES) + up * sin(TAU * corner[0] / SIDES)
				var angle: float = wide + steps[corner[1]][0]
				st.set_color(paint.call(side, steps[corner[1]][1]))
				st.add_vertex((toward * cos(angle) + side * sin(angle)) * 5000.0)
	var material := MapView._material(load("res://shaders/jupiter_air.gdshader"), {"away": away})
	material.render_priority = Material.RENDER_PRIORITY_MIN + 1
	_show(st.commit(), material, self)


func _add_moon(moon: Array) -> void:
	var at: Vector2 = moon[0] * (PI / 180.0)
	var size := 6000.0 * tan(deg_to_rad(moon[1]))
	var low := Color(moon[2] as String)
	var high := Color(moon[3] as String)
	var mark := Color(moon[4] as String)
	var common := {"sun": toward_sun(), "sun_light": light()}
	var node: MeshInstance3D
	if Style.realistic:
		var ball := SphereMesh.new()
		ball.radius = size
		ball.height = size * 2.0
		common.merge({"low": low, "high": high, "mark": mark, "spots": moon[5], "cracks": moon[6], "noise": Style.texture("noise")})
		node = _show(ball, MapView._material(load("res://shaders/real_jupiter_moon.gdshader"), common), self)
	else:
		var noise := FastNoiseLite.new()
		noise.seed = int(size)
		noise.frequency = 1.3
		var paint := func(d: Vector3) -> Color:
			var h := noise.get_noise_3dv(d)
			if (moon[5] > 0.0 and h > 0.30) or (moon[6] > 0.0 and absf(noise.get_noise_3dv(d * 0.7 + Vector3.ONE * 9.0)) < 0.035):
				return mark.lerp(high, 0.25)
			return low.lerp(high, snappedf(clampf(h * 1.6 + 0.55, 0.0, 1.0), 0.34))
		node = _show(MeshKit.globe(size, 3, paint), MapView._material(load("res://shaders/jupiter_moon.gdshader"), common), self)
	node.position = Vector3(sin(at.x) * cos(at.y), sin(at.y), -cos(at.x) * cos(at.y)) * 6000.0
	node.rotation = Vector3(0.3, at.x * 5.0, 0.2)
