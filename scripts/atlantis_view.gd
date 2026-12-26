class_name AtlantisView
extends StationView
## Draws the drowned city: marble, gardens and water on the battle station's grid, and the
## sea with its ruins and fish around the glass tunnel. Under water the air itself turns blue.

const CITY := {true: "res://shaders/real_marble.gdshader", false: "res://shaders/marble.gdshader"}
const BLUE := Color("1d93aa") ## of the sea, far off
const BED := -248.0 ## height of its floor
const ROUND := 24 ## sides of the tunnel
const HAZE := [500.0, 5000.0] ## metres where the air begins to hide things, and where it hides all

var _layers := {} ## name -> material, see Deck.layer
var _swimmers := {} ## kind -> [mesh, material]
var _under := -1.0 ## 1 with the eye under water
var _haze: Color
var _all_shown := true ## or only what can be seen from inside the tunnel
var _shown_from := Vector2i(1 << 30, 0)
var _atlantis: Atlantis


var _open := Vector2i.ZERO ## from which row of chunks to which the canal of the eye goes on above the ground
var _open_from := Vector2i(1 << 30, 0) ## the chunk of the eye then


func _init(land: Surface) -> void:
	_atlantis = land
	_one_sided = true
	super(land)


func _dress_up() -> void:
	_looks_toward_sun = PackedFloat32Array([14, 34, 62, 100, 150, 215, 300, 420])
	var shade := Color(_look.shade)
	var noise: Texture2D = Style.texture("noise") if Style.realistic else null
	var lit := {"sun": _sun, "sun_light": Color(_look.light), "sky_light": shade, "horizon": Color(_look.horizon), "zenith": Color(_look.zenith)}
	_ground_material = _material(load(CITY[Style.realistic]), {"noise": noise, "stone": Style.texture("rock"), "plate": Style.texture("hull")} if Style.realistic else lit)
	var w: Dictionary = _look.water
	var wet := lit.duplicate()
	wet.merge({"tone": Color(w.tone), "deep": Color(w.deep), "glow": 0.0, "shine": 0.5, "seen_below": 1.0}, true)
	if Style.realistic:
		wet.merge({"noise": noise, "shine": 0.62, "tone": Color("7fe6d6"), "deep": Color("35bcbc"), "sun_light": Color(_look.real.sun), "sky_light": Color(_look.real.ambient) * 1.3, "horizon": Color(_look.real.air[1]), "zenith": Color(_look.real.air[0])}, true)
	_layers = {
		"water": _material(load("res://shaders/real_water.gdshader" if Style.realistic else "res://shaders/water.gdshader"), wet),
		"glass": _material(load("res://shaders/tunnel.gdshader")),
		"falls": _material(load("res://shaders/falls.gdshader")),
		"sea": _material(load("res://shaders/undersea.gdshader"), {"noise": noise, "fine": float(Style.realistic), "sun": _sun, "water": BLUE}),
		"shafts": _material(load("res://shaders/shafts.gdshader")),
	}
	for kind: String in ["fish", "ray", "whale"]:
		_swimmers[kind] = [_swimmer(kind), _material(load("res://shaders/swimmer.gdshader"), {"water": BLUE, "circle": {"fish": 5.0, "ray": 4.5, "whale": 1.3}[kind], "pace": {"fish": 0.42, "ray": 0.2, "whale": 0.11}[kind]})]
	for kind: String in ["cypress", "tree", "bush", "urn", "lamp", "shrine", "lotus", "awning", "vines"]:
		_bits[kind] = _bit(kind)
		_far_bits[kind] = _bit(kind, true)


func _add_sky() -> void:
	var real: Dictionary = _look.real
	var horizon := Color(real.air[1] if Style.realistic else _look.horizon)
	var zenith := Color(real.air[0] if Style.realistic else _look.zenith)
	var light := Color(real.sun if Style.realistic else _look.light)
	_haze = horizon
	environment.background_mode = Environment.BG_COLOR
	environment.background_color = horizon
	environment.ambient_light_source = Environment.AMBIENT_SOURCE_COLOR
	environment.ambient_light_color = Color(real.ambient if Style.realistic else _look.shade)
	environment.ambient_light_energy = 1.25 if Style.realistic else 0.95
	environment.fog_enabled = true
	environment.fog_mode = Environment.FOG_MODE_DEPTH
	environment.fog_density = 1.0
	environment.fog_sky_affect = 0.0
	_add_sun(_sun, light)
	var dome := SphereMesh.new()
	dome.radius = 10500.0
	dome.height = 21000.0
	var air := {"horizon": horizon, "zenith": zenith, "sun_light": light, "sun": _sun}
	if Style.realistic:
		var mirrored := ProceduralSkyMaterial.new()
		mirrored.sky_top_color = zenith
		mirrored.sky_horizon_color = horizon
		mirrored.ground_horizon_color = horizon.lerp(Color(_look.water.tone), 0.4)
		mirrored.ground_bottom_color = Color(_look.water.deep)
		_reflect(mirrored)
		_soften(1.65, 420.0)
		air.merge({"cover": real.cover, "noise": Style.texture("noise")})
	_show_sky(dome, _material(load("res://shaders/real_day_sky.gdshader" if Style.realistic else "res://shaders/day_sky.gdshader"), air))
	var paint := StandardMaterial3D.new()
	paint.shading_mode = BaseMaterial3D.SHADING_MODE_UNSHADED
	paint.vertex_color_use_as_albedo = true
	paint.vertex_color_is_srgb = true
	paint.cull_mode = BaseMaterial3D.CULL_DISABLED
	paint.disable_fog = true
	for n in 3: # the high city, far away
		var way := Vector3(-_sun.x, 0, -_sun.z).normalized().rotated(Vector3.UP, [0.5, 2.6, -1.7][n])
		var size: float = [1.0, 0.62, 0.72][n]
		var node := _show(_high_city(horizon, light), paint, _far)
		node.position = way * 9000.0 + Vector3(0, -120, 0)
		node.scale = Vector3.ONE * size
		node.rotation.y = n * 1.3


## Terraces, towers and rings that hang in the air, 3 km high.
func _high_city(haze: Color, light: Color) -> ArrayMesh:
	var made := Deck.new()
	var put := func(s: Solid, n := 14) -> void:
		s.sides = n
		_piece(made, s, Vector3.ZERO, 1.0)
	var marble := AtlantisWorks.MARBLE
	for n in 6:
		var r := 1500.0 - n * 235.0
		put.call(Solid.drum(Vector3(0, n * 190.0 - 200.0, 0), Vector3(0, n * 190.0 + 190.0, 0), r, r * 0.93).painted([marble, AtlantisWorks.SHADE][n % 2]))
		put.call(Solid.drum(Vector3(0, n * 190.0 + 185.0, 0), Vector3(0, n * 190.0 + 205.0, 0), r * 0.96, r * 0.96).painted(AtlantisWorks.LEAF if n % 2 else AtlantisWorks.GOLD))
	put.call(Solid.drum(Vector3(0, 1100, 0), Vector3(0, 2500, 0), 190, 40).painted(marble), 8)
	put.call(Solid.drum(Vector3(0, 2500, 0), Vector3(0, 2900, 0), 70, 3).painted(AtlantisWorks.CRYSTAL, 0.0, 1.0), 6)
	for n in 7:
		var way := Vector3.RIGHT.rotated(Vector3.UP, n * 0.9 + 0.3)
		put.call(Solid.drum(way * 900.0, way * 900.0 + Vector3(0, 1100 + (n * 373) % 500, 0), 80, 30).painted(marble), 8)
		put.call(Solid.drum(way * 900.0 + Vector3(0, 1100 + (n * 373) % 500, 0), way * 900.0 + Vector3(0, 1330 + (n * 373) % 500, 0), 52, 2).painted(AtlantisWorks.GOLD), 8)
	for ring: Array in [[1750.0, 620.0, 26.0, 0.12], [2150.0, 380.0, 18.0, -0.2]]:
		var tilt := Basis(Vector3.BACK, ring[3] as float)
		for k in 28:
			var a: Vector3 = tilt * (Vector3.RIGHT.rotated(Vector3.UP, TAU * k / 28.0) * ring[1])
			var b: Vector3 = tilt * (Vector3.RIGHT.rotated(Vector3.UP, TAU * (k + 1) / 28.0) * ring[1])
			put.call(Solid.drum(a + Vector3(0, ring[0], 0), b + Vector3(0, ring[0], 0), ring[2], ring[2]).painted(AtlantisWorks.GOLD), 6)
	for n in made.points.size():
		var lit := 0.62 + 0.42 * clampf(made.normals[n].dot(_sun), 0.0, 1.0)
		var tone := made.colors[n] * light * (lit if made.more[n].x < 0.5 else 1.0)
		var veil := lerpf(0.72, 0.34, clampf(made.points[n].y / 2400.0, 0.0, 1.0))
		made.colors[n] = Color(tone.lerp(haze, veil), 1.0)
	return _deck_mesh(made)


func follow(eye: Vector3, velocity: Vector3) -> void:
	super(eye, velocity)
	var under := 1.0 if _atlantis.in_tunnel(eye) else 0.0
	if _under < 0.0:
		_under = under
	_under = move_toward(_under, under, get_process_delta_time() * 5.0)
	environment.fog_light_color = _haze.lerp(BLUE, _under)
	environment.fog_depth_begin = lerpf(HAZE[0], 40.0, _under)
	environment.fog_depth_end = lerpf(HAZE[1], 950.0, sqrt(_under))
	environment.fog_depth_curve = lerpf(1.1, 0.75, _under)
	if Style.realistic:
		environment.ambient_light_color = Color(_look.real.ambient).lerp(Color("a5dcd6"), _under)
		environment.ambient_light_energy = lerpf(1.25, 2.0, _under) # so that gold still looks like gold down there
	_hide_hidden()


## Water and rock hide the city from whoever is in the tunnel, all but what stands beyond its ends.
func _hide_hidden() -> void:
	var all := _under < 1.0
	if all == _all_shown and (all or _shown_from == _middle):
		return
	_all_shown = all
	_shown_from = _middle
	for chunk: Vector2i in _pieces:
		_pieces[chunk].visible = all or _seen_from_tunnel(chunk)


func _seen_from_tunnel(chunk: Vector2i) -> bool:
	var aside := absi(chunk.x - _middle.x)
	return aside == 0 or aside <= 2 and _atlantis.passage_part(Vector2i(_middle.x, chunk.y)) < 0


func _above_ground(eye: Vector3) -> bool:
	return eye.y > 1.0 and super(eye)


## From its mouths one can look into a passage and even out at the other end, below all ground.
func _may_show(chunk: Vector2i) -> bool:
	var trench := roundi(_middle.x / float(Station.TRENCH)) * Station.TRENCH
	if absi(chunk.x - trench) > Station.TRENCH / 2: # no other canal leads one's eye down there
		return false
	if _middle != _open_from:
		_open_from = _middle
		_open = Vector2i(_middle.y, _middle.y)
		while _open.x > _middle.y - ceili(EDGE) and _atlantis.passage_part(Vector2i(trench, _open.x)) < 0:
			_open.x -= 1
		while _open.y < _middle.y + ceili(EDGE) and _atlantis.passage_part(Vector2i(trench, _open.y)) < 0:
			_open.y += 1
	return chunk.y <= _open.x or chunk.y >= _open.y


func _finish(job: Job) -> void:
	super(job)
	if Style.realistic and job.step == 1 and _pieces.has(job.chunk): # walls have only a front, but keep light out from behind
		_pieces[job.chunk].cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_DOUBLE_SIDED
	if not _all_shown and _pieces.has(job.chunk):
		_pieces[job.chunk].visible = _seen_from_tunnel(job.chunk)


# Crystals over the canals ------------------------------------------------------------------------

func _port_mesh() -> ArrayMesh:
	var made := Deck.new()
	for up: float in [-1.0, 1.0]:
		var half := Solid.drum(Vector3.ZERO, Vector3(0, up * 15.0, 0), 8, 0.3).painted(AtlantisWorks.SUN, 0.0, 1.0)
		half.sides = 6
		_piece(made, half, Vector3.ZERO, 1.0)
	for k in 14:
		var a := Vector3(cos(TAU * k / 14.0), 0.25 * sin(TAU * k / 7.0), sin(TAU * k / 14.0)) * 15.0
		var b := Vector3(cos(TAU * (k + 1) / 14.0), 0.25 * sin(TAU * (k + 1) / 7.0), sin(TAU * (k + 1) / 14.0)) * 15.0
		_piece(made, Solid.drum(a, b, 1.1, 1.1).painted(AtlantisWorks.GOLD), Vector3.ZERO, 1.0)
	return _deck_mesh(made)


# Chunks ------------------------------------------------------------------------------------------

func _place_extras(job: Job, piece: MeshInstance3D) -> void:
	super(job, piece)
	for m: Mover in _movers.get(job.chunk, []):
		m.node.extra_cull_margin = 16.0 # it is moved every frame or two
	var deck := (job as Plating).deck
	for name: String in deck.layers:
		if name in _layers:
			_show(_deck_mesh(deck.layers[name]), _layers[name], piece)
	for kind: String in _swimmers:
		if not job.places.has(kind):
			continue
		var multi := MultiMesh.new()
		multi.transform_format = MultiMesh.TRANSFORM_3D
		multi.use_colors = true
		multi.mesh = _swimmers[kind][0]
		multi.instance_count = job.places[kind].size() / 16
		multi.buffer = job.places[kind]
		var node := MultiMeshInstance3D.new()
		node.multimesh = multi
		node.material_override = _swimmers[kind][1]
		node.cast_shadow = GeometryInstance3D.SHADOW_CASTING_SETTING_OFF
		node.custom_aabb = AABB(Vector3(-60, -270, -60), Vector3(SIDE + 120, 290, SIDE + 120))
		node.visibility_range_end = 1400.0
		piece.add_child(node)


# On other threads: nothing here may touch nodes ------------------------------------------------

func _build(job: Job) -> void:
	(job as Plating).deck.plain = job.step > 1
	super(job)
	var part := _atlantis.passage_part(job.chunk)
	if part == 0 or part == Atlantis.ALONG - 1:
		_ramp(job as Plating, part)
	elif part > 0 and job.step < 4:
		_sea(job as Plating, part)


## How much sun reaches a corner of the water.
func _corner_sun(water: Deck, chunk: Vector2i, corner: Vector3) -> float:
	var key := Vector2i(corner.round().x, corner.round().z)
	if not water.suns.has(key):
		water.suns[key] = _sunlit(Vector2(chunk) * SIDE, corner + Vector3(0, 0.5, 0))
	return water.suns[key]


func _top_face(deck: Deck, chunk: Vector2i, bends: PackedFloat32Array, x0: int, x1: int, z0: int, z1: int, y: float, sun: float, _trench: bool, _cross: bool) -> void:
	const C := Surface.CELL
	if y < 0.0: # under a ramp
		return
	var a := Vector3(x0 * C + bends[z0], y, z0 * C)
	var b := Vector3(x1 * C + bends[z0], y, z0 * C)
	var c := Vector3(x1 * C + bends[z1], y, z1 * C)
	var d := Vector3(x0 * C + bends[z1], y, z1 * C)
	var ix := chunk.x * Surface.CHUNK + x0
	var iz := chunk.y * Surface.CHUNK + z0
	var dice := _atlantis._roll((ix >> 2) + 777, iz >> 2) >> 11
	if y == Atlantis.WATER or y == Atlantis.POOL:
		var into := deck.layer("water")
		var facet := (_atlantis._roll(ix, iz) >> 7) % 1000 / 1000.0
		# UV.x is how deep it is, UV.y sets facets apart
		var deep := 5.0 if y == Atlantis.WATER else 2.5
		if Style.realistic and z1 - z0 > 1: # far off its triangles would not show
			_quad(into, a, b, c, d, Vector3.UP, Color(1, 1, 1, sun), Color(1, 1, 1, sun), Vector2(deep, facet), Vector2(deep, facet), Vector2.ZERO)
			return
		var parts := x1 - x0
		var smooth := Style.realistic and z1 - z0 == 1 # no hard edges to the shade then
		for n in parts: # triangles that zigzag
			var p := a.lerp(b, float(n) / parts)
			var q := a.lerp(b, float(n + 1) / parts)
			var r := d.lerp(c, float(n + 1) / parts)
			var s := d.lerp(c, float(n) / parts)
			for tri: Array in ([[p, q, s], [q, r, s]] if (ix + n + iz) % 2 else [[p, q, r], [p, r, s]]):
				facet = fposmod(facet + 0.377, 1.0)
				for corner: Vector3 in tri:
					var light := _corner_sun(into, chunk, corner) if smooth else sun
					into.order.append(into.points.size())
					into.points.append(corner)
					into.normals.append(Vector3.UP)
					into.colors.append(Color(1, 1, 1, light))
					into.extra.append(Vector2(deep, facet))
					into.more.append(Vector2.ZERO)
		return
	var tone := AtlantisWorks.MARBLE
	var kind := 1.0
	if y == Atlantis.GARDEN or y > 20.0 and y < Surface.DEPTH and y != 176.0 and y != 118.0:
		tone = [AtlantisWorks.LEAF, Color("7db955"), Color("63a04a")][dice % 3]
		kind = 5.0
	elif y == Surface.DEPTH:
		tone = AtlantisWorks.SHADE if (dice >> 5) % 3 else AtlantisWorks.SAND
	elif y > Surface.DEPTH + 10.0:
		tone = [AtlantisWorks.MARBLE, AtlantisWorks.MARBLE, AtlantisWorks.PATINA, Color("d98a5c"), AtlantisWorks.SHADE][(dice >> 9) % 5]
		kind = 3.0 if tone == AtlantisWorks.PATINA else 1.0
	tone.a = sun
	_quad(deck, a, b, c, d, Vector3.UP, tone, tone, Vector2(x0 * C, z0 * C), Vector2(x1 * C, z1 * C), Vector2(0.0, kind + 0.2))


func _wall(deck: Deck, a: Vector3, b: Vector3, low: float, high: float, facing: float, sun: float, from: Vector2, along: Vector2, line: int) -> void:
	if high < 0.0 or low < 0.0 and absf(b.x - a.x) > absf(b.z - a.z): # steps under a ramp
		return
	var normal := (b - a).cross(Vector3.UP).normalized() * -facing
	var middle := (a + b) * 0.5
	var lit := 0.0
	if normal.dot(_sun) > 0.02:
		lit = sun if high - low < 40.0 else maxf(sun, _sunlit(from, middle + Vector3(0, high - 4.0, 0) + normal * 2.0))
	var tone := _paint[3 + posmod(line * 7 + int(high), 3)]
	var top := Color(tone, lit)
	var foot := Color(tone.lerp(AtlantisWorks.SEA, 0.14) if low < 10.0 else tone.darkened(0.10), minf(lit, sun))
	var kind := 2.0 if high - low > 55.0 and low >= 0.0 else 1.0
	var u0 := fposmod(along.x, 9600.0)
	_quad(deck, a + Vector3(0, low, 0), b + Vector3(0, low, 0), b + Vector3(0, high, 0), a + Vector3(0, high, 0), normal, foot, top, Vector2(u0, low), Vector2(u0 + along.y - along.x, high), Vector2(0.0, kind + posmod(line, 97) / 100.0))


func _piece(deck: Deck, part: Solid, foot: Vector3, sun: float) -> void:
	if part.rough > 2.5:
		_sheet(deck.layer("falls"), part, foot)
		return
	if part.rough > 1.5:
		_sheet(deck.layer("glass"), part, foot, true)
		return
	var before := deck.more.size()
	super(deck, part, foot, sun)
	var kind: float = AtlantisWorks.STUFF.get(Color(part.tint, 1.0), 1 if maxf(part.box.length(), maxf(part.ra, part.rb) * 2.0) > 9.0 else 0)
	var own := 0.01 * (absi(int(part.a.x * 7.0 + part.a.y * 3.0 + part.a.z)) % 90)
	if part.glow >= 0.5:
		kind = 0.0
	for n in range(before, deck.more.size()):
		deck.more[n].y = kind + own + 0.002


func _plain_piece(deck: Deck, part: Solid, foot: Vector3) -> void:
	super._piece(deck, part, foot, 1.0)


## A thin upright box as one sheet, or a level one.
func _sheet(deck: Deck, part: Solid, foot: Vector3, level := false) -> void:
	var m := foot + part.a
	var side := part.basis.x * part.box.x
	var up := part.basis.z * part.box.z if level else part.basis.y * part.box.y
	var tall := part.box.z if level else part.box.y
	_quad(deck, m - side - up, m + side - up, m + side + up, m - side + up, Vector3.UP if level else part.basis.z, Color.WHITE, Color.WHITE, Vector2.ZERO, Vector2(part.box.x * 2.0, tall * 2.0), Vector2.ZERO)


## A bar along a wall, without the sides nobody sees. `level`: 1 draws its top and bottom, 0 only
## the top and -1 only the bottom.
func _ledge(deck: Deck, middle: Vector3, half: Vector3, turned: Basis, off: Vector3, tone: Color, kind: int, level: int, ends: bool) -> void:
	var x := turned.x * half.x
	var y := Vector3(0, half.y, 0)
	var out := turned.z * signf(turned.z.dot(off))
	var z := out * half.z
	var size := half * 2.0
	var more := Vector2(0.0, kind + 0.002 + 0.01 * (absi(int(middle.x * 7.0 + middle.y * 3.0 + middle.z)) % 90))
	_quad(deck, middle + z - x - y, middle + z + x - y, middle + z + x + y, middle + z - x + y, out, tone, tone, Vector2.ZERO, Vector2(size.x, size.y), more)
	for side: float in [-1.0, 1.0]:
		if level == 1 or (side > 0.0) == (level == 0):
			_quad(deck, middle + y * side - x - z, middle + y * side + x - z, middle + y * side + x + z, middle + y * side - x + z, Vector3.UP * side, tone, tone, Vector2.ZERO, Vector2(size.x, size.z), more)
		if ends:
			_quad(deck, middle + x * side - z - y, middle + x * side + z - y, middle + x * side + z + y, middle + x * side - z + y, turned.x * side, tone, tone, Vector2.ZERO, Vector2(size.z, size.y), more)


## Cornices, pilasters, vines and water along the walls of a canal.
func _trim(deck: Deck, chunk: Vector2i, ups: PackedFloat32Array, sunny: PackedFloat32Array, bends: PackedFloat32Array) -> void:
	const N := Surface.CHUNK
	const C := Surface.CELL
	var part := _atlantis.passage_part(chunk)
	if part > 0 and part < Atlantis.ALONG - 1:
		return
	for side: float in [-1.0, 1.0]:
		for z in N:
			var wall := _wall_line(ups, z, side)
			if wall.y < 60.0:
				continue
			var a := Vector3(wall.x * C + bends[z], 0, z * C)
			var b := Vector3(wall.x * C + bends[z + 1], 0, (z + 1) * C)
			var sun := 0.0 if side * _sun.x > 0.0 else sunny[z * N + clampi(int(wall.x) - (0 if side < 0.0 else 1), 0, N - 1)]
			var way := (b - a).normalized()
			var turned := Basis(way, Vector3.UP, way.cross(Vector3.UP))
			var middle := (a + b) * 0.5
			var half := a.distance_to(b) * 0.5
			var off := Vector3(-side, 0, 0)
			var ends := z == 0 or z == N - 1 or _wall_line(ups, z - 1, side) != wall or _wall_line(ups, z + 1, side) != wall
			_ledge(deck, middle + off * 1.6 + Vector3(0, wall.y - 2.5, 0), Vector3(half, 2.6, 2.6), turned, off, Color(AtlantisWorks.MARBLE, sun), 1, 1, ends)
			_ledge(deck, middle + off * 1.2 + Vector3(0, wall.y - 7.0, 0), Vector3(half, 1.2, 1.8), turned, off, Color(AtlantisWorks.GOLD, sun), 3, -1, ends)
			_ledge(deck, middle + off * 1.0 + Vector3(0, 3.0, 0), Vector3(half, 3.4, 1.6), turned, off, Color(AtlantisWorks.SHADE, sun), 1, 0, ends)
			var dice := _atlantis._roll(chunk.x * 40 + int(wall.x) + 300, chunk.y * N + z) >> 5
			if posmod(z + chunk.y * N, 4) == 1:
				var tall := (wall.y - 10.0) * 0.5
				_piece(deck, Solid.drum(a + off * 2.0 + Vector3(0, 6, 0), a + off * 2.0 + Vector3(0, tall * 2.0, 0), 3.6, 3.0).painted(AtlantisWorks.MARBLE).with_buried(3), Vector3.ZERO, sun)
				_piece(deck, Solid.block(a + off * 2.0 + Vector3(0, tall * 2.0 + 1.0, 0), Vector3(5, 2, 4.4), turned).painted(AtlantisWorks.GOLD), Vector3.ZERO, sun)
			elif dice % 100 < 7: # a waterfall
				var fall := Solid.block(middle + off * 4.0 + Vector3(0, wall.y * 0.5, 0), Vector3(half * 0.8, wall.y * 0.5, 1), Basis(way, Vector3.UP, off))
				fall.rough = 3.0
				_piece(deck, fall, Vector3.ZERO, 1.0)
				for k in 3:
					_piece(deck, Solid.ball(middle + off * 5.0 + way * (k - 1) * 8.0 + Vector3(0, 0.5, 0), 4.5).painted(AtlantisWorks.FOAM), Vector3.ZERO, 1.0)
			elif dice % 100 < 34: # vines
				for k in 3:
					var from := middle + off * 2.4 + way * ((k - 1) * 7.0) + Vector3(0, wall.y, 0)
					var vine := Solid.drum(from, from - Vector3(0, 16.0 + (dice >> (8 + k * 5)) % 48, 0), 2.7, 0.5).painted(AtlantisWorks.LEAF).with_buried(3)
					vine.sides = 5
					_piece(deck, vine, Vector3.ZERO, maxf(sun, 0.3))
			elif dice % 100 < 42 and wall.y > 150.0: # someone in bronze keeps watch
				var foot := middle + off * 7.0
				_piece(deck, Solid.block(foot + Vector3(0, 44, 0), Vector3(7, 3, 6)).painted(AtlantisWorks.SHADE), Vector3.ZERO, sun)
				_piece(deck, Solid.drum(foot + Vector3(0, 46, 0), foot + Vector3(0, 60, 0), 3.8, 2.8).painted(AtlantisWorks.PATINA).with_buried(3), Vector3.ZERO, sun)
				_piece(deck, Solid.drum(foot + Vector3(0, 60, 0), foot + Vector3(0, 71, 0), 2.6, 4.2).painted(AtlantisWorks.PATINA).with_buried(1), Vector3.ZERO, sun)
				_piece(deck, Solid.ball(foot + Vector3(0, 75.5, 0), 2.7).painted(AtlantisWorks.GOLD), Vector3.ZERO, sun)


## Trees, urns, lamps and little buildings.
func _strew(job: Plating, _from: Vector2, ups: PackedFloat32Array, sunny: PackedFloat32Array, bends: PackedFloat32Array, _trench: bool) -> void:
	const N := Surface.CHUNK
	const C := Surface.CELL
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 9])
	for z in N:
		for x in N:
			var y := ups[z * N + x]
			var kinds: Array
			var many := 1
			if y < 0.0 or y == Atlantis.WATER:
				continue
			elif y == Atlantis.POOL:
				kinds = ["lotus"]
			elif y == Atlantis.GARDEN:
				kinds = ["cypress", "tree", "tree", "bush", "bush"]
				many = 3
			elif y < Surface.DEPTH and y > 20.0 and y != 176.0 and y != 118.0:
				kinds = ["bush", "tree", "cypress", "bush"]
				many = 2
			elif y == Surface.DEPTH:
				kinds = ["lamp", "urn", "cypress", "awning"]
				many = int(rng.randf() < 0.35)
			elif y < 20.0:
				kinds = ["urn", "lamp"]
				many = int(rng.randf() < 0.5)
			else:
				kinds = ["shrine", "urn", "bush"]
				many = int(rng.randf() < 0.4)
			for n in many:
				var kind: String = kinds[rng.randi() % kinds.size()]
				var green := kind in ["cypress", "tree", "bush"]
				var turn := Basis(Vector3.UP, rng.randf() * TAU if green else PI * 0.5 * (rng.randi() % 4)).scaled(Vector3.ONE * rng.randf_range(0.75, 1.25))
				var spread := 0.38 if many > 1 else 0.0
				var at := Vector3((x + 0.5 + rng.randf_range(-spread, spread)) * C + (bends[z] + bends[z + 1]) * 0.5, y, (z + 0.5 + rng.randf_range(-spread, spread)) * C)
				_put_bit(job, kind, turn, at, rng.randf_range(0.88, 1.0), sunny[z * N + x])


func _bit(kind: String, plain := false) -> ArrayMesh:
	var deck := Deck.new()
	deck.plain = plain
	var ball := func(at: Vector3, r: float, tone: Color) -> void:
		var s := Solid.ball(at, r).painted(tone)
		s.sides = 5 if plain else 6
		_piece(deck, s, Vector3.ZERO, 1.0)
	var bar := func(a: Vector3, b: Vector3, r: float, end: float, tone: Color, glow := 0.0, hidden := 0) -> void:
		var s := Solid.drum(a, b, r, end).painted(tone, 0.0, glow).with_buried(hidden)
		s.sides = 4 if plain and r < 1.0 else 6
		_piece(deck, s, Vector3.ZERO, 1.0)
	match kind:
		"cypress":
			bar.call(Vector3.ZERO, Vector3(0, 3, 0), 0.6, 0.6, AtlantisWorks.BRONZE, 0.0, 3)
			bar.call(Vector3(0, 2, 0), Vector3(0, 8, 0), 1.4, 2.3, AtlantisWorks.LEAF, 0.0, 2)
			bar.call(Vector3(0, 8, 0), Vector3(0, 20, 0), 2.3, 0.2, AtlantisWorks.LEAF, 0.0, 3)
		"tree":
			bar.call(Vector3.ZERO, Vector3(0, 6, 0), 0.8, 0.5, AtlantisWorks.BRONZE, 0.0, 3)
			ball.call(Vector3(0, 9, 0), 4.6, AtlantisWorks.LEAF)
			ball.call(Vector3(3, 7.4, 1.4), 3.0, AtlantisWorks.LEAF)
		"bush":
			ball.call(Vector3(0, 1.4, 0), 2.7, AtlantisWorks.LEAF)
			ball.call(Vector3(2.4, 1.0, 0.8), 1.6, Color("e58fb0"))
		"urn":
			bar.call(Vector3.ZERO, Vector3(0, 3, 0), 1.9, 1.4, AtlantisWorks.SHADE, 0.0, 1)
			bar.call(Vector3(0, 3, 0), Vector3(0, 6, 0), 0.8, 2.2, AtlantisWorks.GOLD, 0.0, 3)
			ball.call(Vector3(0, 6.8, 0), 2.1, AtlantisWorks.LEAF)
		"lamp":
			bar.call(Vector3.ZERO, Vector3(0, 9, 0), 0.7, 0.4, AtlantisWorks.GOLD, 0.0, 3)
			bar.call(Vector3(0, 9, 0), Vector3(0, 12, 0), 1.3, 0.2, AtlantisWorks.CRYSTAL, 1.0, 2)
		"shrine":
			for k in 4:
				var a := TAU * k / 4.0 + 0.785
				bar.call(Vector3(cos(a) * 5.0, 0, sin(a) * 5.0), Vector3(cos(a) * 5.0, 9, sin(a) * 5.0), 0.8, 0.7, AtlantisWorks.MARBLE, 0.0, 3)
			bar.call(Vector3(0, 9, 0), Vector3(0, 10.4, 0), 7.2, 7.2, AtlantisWorks.MARBLE)
			bar.call(Vector3(0, 10.4, 0), Vector3(0, 15, 0), 6.6, 0.5, AtlantisWorks.GOLD, 0.0, 3)
		"lotus":
			for k in 5:
				var a := TAU * k / 5.0
				bar.call(Vector3(cos(a) * 6.0, 0.1, sin(a) * 6.0), Vector3(cos(a) * 6.0, 0.4, sin(a) * 6.0), 2.4, 2.4, AtlantisWorks.LEAF, 0.0, 1)
			bar.call(Vector3(0, 0, 0), Vector3(0, 5, 0), 2.6, 1.6, AtlantisWorks.MARBLE, 0.0, 1)
			bar.call(Vector3(0, 5, 0), Vector3(0, 13, 0), 0.8, 1.7, AtlantisWorks.FOAM)
		"awning":
			for x: float in [-4.0, 4.0]:
				bar.call(Vector3(x, 0, 2.5), Vector3(x, 5, 2.5), 0.3, 0.3, AtlantisWorks.GOLD, 0.0, 3)
				bar.call(Vector3(x, 0, -2.5), Vector3(x, 6.5, -2.5), 0.3, 0.3, AtlantisWorks.GOLD, 0.0, 3)
			_piece(deck, Solid.block(Vector3(0, 5.9, 0), Vector3(5, 0.25, 3.6), Basis(Vector3.RIGHT, 0.3)).painted(AtlantisWorks.LAPIS), Vector3.ZERO, 1.0)
		_:
			bar.call(Vector3.ZERO, Vector3(0, -14, 0), 1.6, 0.3, AtlantisWorks.LEAF)
	return _deck_mesh(deck)


# The way under the sea -------------------------------------------------------------------------------

## A place on a ring around the way: `turn` from the right hand side over the top. The ring is
## cut along the rows of the grid, so that it fits the walls at both ends.
func _around(chunk: Vector2i, z: float, radius: float, middle: float, turn: float) -> Vector3:
	var whole := chunk.y * SIDE + z
	return Vector3(SIDE * 0.5 + _atlantis.bend(whole) + cos(turn) * radius / _atlantis._square(whole), middle + sin(turn) * radius, z)


## The slope that leads down, and the bell at its foot.
func _ramp(job: Plating, part: int) -> void:
	var deck := job.deck
	var start := part * SIDE
	const C := Surface.CELL
	var sun := 0.75
	for n in Surface.CHUNK:
		var ends: Array[Vector3] = []
		for z: float in [n * C, (n + 1) * C]:
			var whole := job.chunk.y * SIDE + z
			var x := SIDE * 0.5 + _atlantis.bend(whole)
			for side: float in [-1.0, 1.0]:
				ends.append(Vector3(x + side * Atlantis.BESIDE, Atlantis.floor_of(start + z), z))
		var normal := (ends[2] - ends[0]).cross(ends[1] - ends[0]).normalized()
		var tone := Color(AtlantisWorks.MARBLE if n % 2 else AtlantisWorks.SHADE, sun)
		_quad(deck, ends[0], ends[1], ends[3], ends[2], normal, tone, tone, Vector2(0, n * C), Vector2(Atlantis.BESIDE * 2.0, (n + 1) * C), Vector2(0.0, 1.1))
		# Lines of light that point the way
		if n % 2 == 0:
			var way := (ends[2] - ends[0]).normalized()
			for side: float in [-1.0, 1.0]:
				var turned := Basis((ends[1] - ends[0]).normalized(), normal, way)
				_piece(deck, Solid.block((ends[0] + ends[3]) * 0.5 + (ends[1] - ends[0]).normalized() * side * 58.0 + normal * 0.6, Vector3(1.4, 0.5, 11), turned).painted(AtlantisWorks.CRYSTAL, 0.0, 1.0), Vector3.ZERO, 1.0)
		for side in 2:
			_piece(deck, Solid.drum(ends[side] + Vector3(0, 1.5, 0), ends[side + 2] + Vector3(0, 1.5, 0), 2.6, 2.6).painted(AtlantisWorks.GOLD), Vector3.ZERO, sun)
	const STEPS := 6
	for n in STEPS: # the bell, up to the level of the water
		var rows: Array[PackedVector3Array] = []
		for m: int in [n, n + 1]:
			var left := Atlantis.BELL * (1.0 - float(m) / STEPS)
			var into := Atlantis.RAMP - left if part == 0 else Atlantis.LONG - Atlantis.RAMP + left
			var radius := Atlantis.TUBE + Atlantis.BELL_WIDE * left / Atlantis.BELL
			var top := asin(minf(-Atlantis.HIGH / radius, 1.0))
			var row := PackedVector3Array()
			for k in ROUND + 1:
				row.append(_around(job.chunk, into - start, radius, Atlantis.HIGH, lerpf(top, -PI - top, float(k) / ROUND)))
			rows.append(row)
		for k in ROUND:
			var inward := (Vector3((rows[0][0].x + rows[0][ROUND].x) * 0.5, Atlantis.HIGH, rows[0][k].z) - rows[0][k]).normalized()
			var normal := (rows[0][k + 1] - rows[0][k]).cross(rows[1][k] - rows[0][k]).normalized()
			normal *= 1.0 if normal.dot(inward) > 0.0 else -1.0
			var gold := n == STEPS - 1
			var tone := Color(AtlantisWorks.GOLD if gold else AtlantisWorks.MARBLE, 0.35)
			_quad(deck, rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k], normal, tone, tone, Vector2(k * 21.0, n * 18.0), Vector2((k + 1) * 21.0, (n + 1) * 18.0), Vector2(0.0, 3.1 if gold else 1.1))


## The glass, and everything to be seen through it.
func _sea(job: Plating, part: int) -> void:
	var glass := job.deck.layer("glass")
	var sea := job.deck.layer("sea")
	var start := part * SIDE
	var rng := RandomNumberGenerator.new()
	rng.seed = hash([_land.dice, job.chunk.x, job.chunk.y, 41])
	const C := Surface.CELL
	const N := Surface.CHUNK
	var arc := TAU * Atlantis.TUBE / ROUND
	for n in N:
		var rows: Array[PackedVector3Array] = []
		for z: float in [n * C, (n + 1) * C]:
			var row := PackedVector3Array()
			for k in ROUND + 1:
				row.append(_around(job.chunk, z, Atlantis.TUBE, Atlantis.deep(start + z), TAU * k / ROUND))
			rows.append(row)
		for k in ROUND:
			var normal := (Vector3((rows[0][0].x + rows[0][ROUND / 2].x) * 0.5, Atlantis.deep(start + n * C), n * C) - (rows[0][k] + rows[0][k + 1]) * 0.5).normalized()
			_quad(glass, rows[0][k], rows[0][k + 1], rows[1][k + 1], rows[1][k], normal, Color.WHITE, Color.WHITE, Vector2(k * arc, n * C), Vector2((k + 1) * arc, (n + 1) * C), Vector2.ZERO)
		if n % 4 == 0:
			_hoop(job.deck, job.chunk, n * C, start, n % 8 == 0)
	# The bed, in uneven dunes
	var spots := PackedVector3Array()
	for z in N / 2 + 1:
		for x in N / 2 + 1:
			var wx := (job.chunk.x * N + x * 2) * C
			var wz := (job.chunk.y * N + z * 2) * C
			var away := absf(x - N / 4.0) / (N / 4.0)
			var y := BED + _atlantis._rough.get_noise_2d(wx, wz) * 13.0 + 26.0 * away * away
			spots.append(Vector3(x * 2 * C + _atlantis.bend(wz), minf(y, Atlantis.deep(start + z * 2 * C) - Atlantis.TUBE - 6.0), z * 2 * C))
	var row := N / 2 + 1
	for z in N / 2:
		for x in N / 2:
			var i := z * row + x
			for tri: Array in [[i, i + 1, i + row], [i + row + 1, i + row, i + 1]]:
				var tone := Color("f0dcae").darkened(rng.randf() * 0.12)
				_facet_on(sea, spots[tri[0]], spots[tri[1]], spots[tri[2]], tone)
	# Rock at both sides, so that the sea has an end
	for side in 2:
		for z in N / 2:
			var a := spots[z * row + side * (row - 1)]
			var b := spots[(z + 1) * row + side * (row - 1)]
			var out := Vector3(1.0 - 2.0 * side, 0, 0)
			_quad(sea, a, b, Vector3(b.x, 0, b.z), Vector3(a.x, 0, a.z), out, Color("7fb4bd"), Color("a8dcd8"), Vector2.ZERO, Vector2.ONE, Vector2(0, 1))
	if part == 1 or part == Atlantis.ALONG - 2:
		_end_wall(sea, job.chunk, 0.0 if part == 1 else SIDE)
	_ruins(sea, job.chunk, start, rng)
	for n in 9: # light from above
		var side := -1.0 if n % 2 else 1.0
		var z := rng.randf() * SIDE
		var top := Vector3(SIDE * 0.5 + _atlantis.bend(job.chunk.y * SIDE + z) + side * rng.randf_range(40, 215), -2, z)
		var down := -_sun * (230.0 / _sun.y)
		var wide := Vector3(-_sun.z, 0, _sun.x).normalized() * rng.randf_range(9, 26)
		var shafts := job.deck.layer("shafts")
		_quad(shafts, top - wide, top + wide, top + wide * 1.5 + down, top - wide * 1.5 + down, Vector3.UP, Color.WHITE, Color.WHITE, Vector2.ZERO, Vector2.ONE, Vector2(rng.randf(), 0))
	if job.step == 1:
		_stock(job, start, rng)


## A golden rib around the glass, some with light in them.
func _hoop(deck: Deck, chunk: Vector2i, z: float, start: float, bright: bool) -> void:
	var middle := Atlantis.deep(start + z)
	for k in ROUND:
		var a := TAU * k / ROUND
		var b := TAU * (k + 1) / ROUND
		for face: Array in [[-2.2, 0.0, 2.2, 0.0], [-2.2, 0.0, -2.2, 4.0], [2.2, 0.0, 2.2, 4.0]]: # inner side, then the flanks
			var p: Array[Vector3] = []
			for corner: Array in [[face[0], face[1], a], [face[0], face[1], b], [face[2], face[3], b], [face[2], face[3], a]]:
				p.append(_around(chunk, z, Atlantis.TUBE - 1.0 + corner[1], middle, corner[2]) + Vector3(0, 0, corner[0]))
			var normal := (Vector3(p[0].x, middle, p[0].z) - p[0]).normalized() if face[0] != face[2] else Vector3(0, 0, signf(face[0]))
			var tone := Color(AtlantisWorks.GOLD, 0.5)
			_quad(deck, p[0], p[1], p[2], p[3], normal, tone, tone, Vector2(k * 21.0, 0), Vector2((k + 1) * 21.0, 4), Vector2(0.0, 3.1))
		if bright and k % 3 == 0:
			var lamp := Solid.ball(_around(chunk, z, Atlantis.TUBE - 2.0, middle, a), 2.2).painted(AtlantisWorks.CRYSTAL, 0.0, 1.0)
			lamp.sides = 6
			_piece(deck, lamp, Vector3.ZERO, 1.0)


## Where the sea ends at the foot of a ramp: a wall with a round hole.
func _end_wall(sea: Deck, chunk: Vector2i, z: float) -> void:
	for k in ROUND:
		var corners: Array[Vector3] = []
		for turn: float in [TAU * k / ROUND, TAU * (k + 1) / ROUND]:
			var on := _around(chunk, z, Atlantis.TUBE, Atlantis.HIGH, turn)
			var way := Vector2(cos(turn), sin(turn))
			var up := (0.0 - Atlantis.HIGH) if way.y > 0.0 else (Atlantis.HIGH - BED + 10.0)
			var far := minf(SIDE * 0.5 / maxf(absf(way.x), 0.001), up / maxf(absf(way.y), 0.001))
			corners.append(on)
			corners.append(Vector3(on.x + way.x * (far - Atlantis.TUBE), Atlantis.HIGH + way.y * far, on.z))
		_quad(sea, corners[0], corners[1], corners[3], corners[2], Vector3(0, 0, 1.0 if z == 0.0 else -1.0), Color("9fb9b6"), Color("7a9ea6"), Vector2.ZERO, Vector2.ONE, Vector2(0, 1))


func _facet_on(deck: Deck, a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
	var normal := (c - a).cross(b - a).normalized()
	normal *= signf(normal.y)
	for p: Vector3 in [a, b, c]:
		deck.order.append(deck.points.size())
		deck.points.append(p)
		deck.normals.append(normal)
		deck.colors.append(tone)
		deck.extra.append(Vector2.ZERO)
		deck.more.append(Vector2.ZERO)


## An older city that sank: columns, arches, heads of giants, and what has grown on it.
func _ruins(sea: Deck, chunk: Vector2i, start: float, rng: RandomNumberGenerator) -> void:
	var stone := Color("cfd6c6")
	var put := func(s: Solid, foot: Vector3, kind := 0.0) -> void:
		var before := sea.more.size()
		_plain_piece(sea, s, foot)
		for n in range(before, sea.more.size()):
			sea.more[n].y = kind
			if kind >= 5.0:
				sea.extra[n] = Vector2(0, maxf(sea.points[n].y - foot.y, 0.0))
	var spot := func(aside: float, z: float) -> Vector3:
		return Vector3(SIDE * 0.5 + _atlantis.bend(chunk.y * SIDE + z) + aside, BED - 4.0 + 26.0 * pow(aside / 240.0, 2.0), z)
	for side: float in [-1.0, 1.0]:
		var aside := side * rng.randf_range(128, 150)
		var z0 := rng.randf_range(20, 120)
		match rng.randi() % 4:
			0, 1: # a row of columns that still carries something
				for n in 6:
					var foot: Vector3 = spot.call(aside, z0 + n * 44.0)
					var tall := 128.0 if rng.randf() < 0.7 else rng.randf_range(30, 90)
					put.call(Solid.drum(Vector3.ZERO, Vector3(0, tall, 0), 8, 6.6).painted(stone), foot)
					put.call(Solid.block(Vector3(0, 4, 0), Vector3(12, 5, 12)).painted(stone.darkened(0.1)), foot)
					if tall == 128.0:
						put.call(Solid.block(Vector3(0, 131, 0), Vector3(11, 4, 11)).painted(stone), foot)
						if n < 5 and rng.randf() < 0.65:
							put.call(Solid.block(Vector3(0, 140, 22), Vector3(9, 6, 23)).painted(stone.darkened(0.06)), foot)
			2: # arches
				for n in 3:
					var foot: Vector3 = spot.call(aside, z0 + n * 92.0)
					for k in 9:
						var a := PI * k / 9.0
						var b := PI * (k + 1) / 9.0
						put.call(Solid.drum(Vector3(0, 74 + sin(a) * 44.0, -cos(a) * 40.0), Vector3(0, 74 + sin(b) * 44.0, -cos(b) * 40.0), 7, 7).painted(stone), foot)
					for end: float in [-1.0, 1.0]:
						put.call(Solid.drum(Vector3(0, 0, end * 40.0), Vector3(0, 76, end * 40.0), 9, 7).painted(stone), foot)
			3: # the head of a giant, half in the sand
				var foot: Vector3 = spot.call(aside + side * 22.0, z0 + 130.0)
				var look := Basis(Vector3.UP, side * 1.2) * Basis(Vector3.BACK, 0.22)
				for bit: Array in [[Vector3(0, 52, 0), 44.0], [Vector3(0, 82, 6), 38.0]]:
					var ball := Solid.ball(look * bit[0], bit[1]).painted(stone)
					ball.sides = 12
					put.call(ball, foot)
				put.call(Solid.drum(look * Vector3(0, 74, -34), look * Vector3(0, 50, -52), 5, 11).painted(stone.darkened(0.05)), foot)
				put.call(Solid.block(look * Vector3(0, 82, -36), Vector3(26, 5, 6), look).painted(stone), foot)
				for eye: float in [-1.0, 1.0]:
					put.call(Solid.ball(look * Vector3(eye * 15.0, 70, -37), 6).painted(AtlantisWorks.CRYSTAL, 0.0, 0.9), foot)
				put.call(Solid.drum(look * Vector3(0, 98, 0), look * Vector3(0, 106, 0), 43, 45).painted(Color("c9a24a")), foot)
		for n in 9: # weed
			var foot: Vector3 = spot.call(side * rng.randf_range(108, 215), rng.randf() * SIDE)
			for k in 3:
				var off := Vector3(rng.randf_range(-7, 7), 0, rng.randf_range(-7, 7))
				var tall := rng.randf_range(50, 135)
				for bit in 4:
					var weed := Solid.drum(off + Vector3(0, tall * bit / 4.0, 0), off + Vector3(0, tall * (bit + 1) / 4.0, 0), 2.4 - bit * 0.5, 1.9 - bit * 0.5).painted([Color("5fd07a"), Color("a6d84e"), Color("4fc9a4")][(n + k) % 3])
					weed.sides = 4
					put.call(weed, foot, 5.0)
		for n in 12: # coral
			var foot: Vector3 = spot.call(side * rng.randf_range(92, 220), rng.randf() * SIDE)
			var tone: Color = [Color("ff7f6b"), Color("ffb35c"), Color("d86fc0"), Color("8f7bff"), Color("ffe08a")][rng.randi() % 5]
			var size := rng.randf_range(5, 13)
			if n % 3 == 0:
				put.call(Solid.ball(Vector3(0, size * 0.7, 0), size).painted(tone), foot)
			else:
				for k in 5:
					var way := Vector3(cos(k * 1.3 + n), 1.5, sin(k * 1.3 + n)).normalized()
					put.call(Solid.drum(Vector3.ZERO, way * size * 2.6, size * 0.28, size * 0.14).painted(tone, 0.0, 0.25), foot)
		for n in 3: # crystals that still glow
			var foot: Vector3 = spot.call(side * rng.randf_range(100, 200), rng.randf() * SIDE)
			for k in 3:
				var way := Vector3(cos(k * 2.1 + n) * 0.5, 1.5, sin(k * 2.1 + n) * 0.5).normalized()
				var shard := Solid.drum(Vector3.ZERO, way * rng.randf_range(18, 40), 4.5, 0.6).painted(AtlantisWorks.CRYSTAL, 0.0, 0.9)
				shard.sides = 5
				put.call(shard, foot)


## Fish in schools, rays, and now and then a whale.
func _stock(job: Plating, start: float, rng: RandomNumberGenerator) -> void:
	var add := func(kind: String, at: Vector3, size: float, tone: Color, phase: float) -> void:
		if not job.places.has(kind):
			job.places[kind] = PackedFloat32Array()
		job.places[kind].append_array([size, 0.0, 0.0, at.x, 0.0, size, 0.0, at.y, 0.0, 0.0, size, at.z, tone.r, tone.g, tone.b, phase])
	var middle := func(z: float) -> float: return SIDE * 0.5 + _atlantis.bend(job.chunk.y * SIDE + z)
	for school in 7:
		var side := -1.0 if school % 2 else 1.0
		var z := rng.randf() * SIDE
		var at := Vector3(middle.call(z) + side * rng.randf_range(142, 172), rng.randf_range(-190, -40), z)
		var tone: Color = [Color("ffb03b"), Color("ff6f61"), Color("f4f4ff"), Color("ffe45c"), Color("6fe0ff")][rng.randi() % 5]
		var phase := rng.randf() * 0.7
		var size := rng.randf_range(5.0, 9.0)
		for n in 16:
			add.call("fish", at + Vector3(rng.randfn(0, 7), rng.randfn(0, 9), rng.randfn(0, 7)), size * rng.randf_range(0.8, 1.2), tone, phase + rng.randf() * 0.16)
	for n in 2:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		var z := rng.randf() * SIDE
		add.call("ray", Vector3(middle.call(z) + side * 160.0, rng.randf_range(-130, -50), z), rng.randf_range(8, 13), Color("8fb6d6"), rng.randf())
	if rng.randf() < 0.45:
		var side := -1.0 if rng.randf() < 0.5 else 1.0
		add.call("whale", Vector3(middle.call(SIDE * 0.5) + side * 172.0, rng.randf_range(-110, -60), SIDE * 0.5), 34.0, Color("7fa3c4"), rng.randf())


## Swimmers, one unit long, nose along +X. UV says how a corner moves, see the shader.
func _swimmer(kind: String) -> ArrayMesh:
	var made := Deck.new()
	var face := func(a: Vector3, b: Vector3, c: Vector3, tone: Color) -> void:
		var normal := (b - a).cross(c - a).normalized()
		for p: Vector3 in [a, b, c]:
			made.order.append(made.points.size())
			made.points.append(p)
			made.normals.append(normal * (1.0 if normal.dot((a + b + c) / 3.0) >= 0.0 else -1.0))
			made.colors.append(tone)
			made.extra.append(Vector2(clampf(0.2 - p.x, 0.0, 1.0), clampf(absf(p.z) * 1.6 - 0.2, 0.0, 1.0) if kind == "ray" else 0.0))
			made.more.append(Vector2.ZERO)
	var light := Color.WHITE
	var dark := Color(0.62, 0.66, 0.74)
	if kind == "ray":
		for side: float in [-1.0, 1.0]:
			var tip := Vector3(-0.12, 0, side * 0.72)
			face.call(Vector3(0.5, 0, 0), tip, Vector3(0, 0.09, 0), light)
			face.call(Vector3(-0.4, 0, 0), tip, Vector3(0, 0.09, 0), light)
			face.call(Vector3(0.5, 0, 0), tip, Vector3(0, -0.07, 0), dark)
			face.call(Vector3(-0.4, 0, 0), tip, Vector3(0, -0.07, 0), dark)
		face.call(Vector3(-0.38, 0, 0.02), Vector3(-0.38, 0, -0.02), Vector3(-1.1, 0, 0), dark)
		return _deck_mesh(made)
	# Rings of a body along X: place, height, half width
	var body := [[0.5, 0.0, 0.0], [0.36, 0.11, 0.055], [0.1, 0.19, 0.09], [-0.2, 0.12, 0.05], [-0.42, 0.03, 0.015]]
	if kind == "whale":
		body = [[0.5, 0.03, 0.03], [0.42, 0.11, 0.10], [0.2, 0.15, 0.14], [-0.1, 0.13, 0.11], [-0.35, 0.05, 0.04], [-0.46, 0.02, 0.02]]
	for n in body.size() - 1:
		for k in 6:
			var p: Array[Vector3] = []
			for corner: Array in [[n, k], [n, k + 1], [n + 1, k + 1], [n + 1, k]]:
				var ring: Array = body[corner[0]]
				p.append(Vector3(ring[0], sin(TAU * corner[1] / 6.0) * ring[1], cos(TAU * corner[1] / 6.0) * ring[2]))
			var tone := light if k >= 3 else dark if kind == "whale" else light.darkened(0.12)
			face.call(p[0], p[1], p[2], tone)
			face.call(p[0], p[2], p[3], tone)
	if kind == "whale":
		for side: float in [-1.0, 1.0]:
			face.call(Vector3(-0.42, 0, 0), Vector3(-0.60, 0.02, side * 0.20), Vector3(-0.50, 0, 0), dark)
			face.call(Vector3(0.24, -0.06, side * 0.11), Vector3(0.02, -0.16, side * 0.34), Vector3(0.10, -0.07, side * 0.11), dark)
	else:
		face.call(Vector3(-0.38, 0, 0), Vector3(-0.60, 0.15, 0), Vector3(-0.52, 0, 0), dark)
		face.call(Vector3(-0.38, 0, 0), Vector3(-0.60, -0.15, 0), Vector3(-0.52, 0, 0), dark)
		face.call(Vector3(0.2, 0.16, 0), Vector3(-0.12, 0.27, 0), Vector3(-0.12, 0.12, 0), dark)
	return _deck_mesh(made)
