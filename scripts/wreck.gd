class_name Wreck
extends Node3D
## A ship that has just been destroyed: its own hull torn into pieces that tumble on,
## bounce off whatever they meet, burn and trail smoke, until the engine core goes up too.

const GRAVITY := 34.0 ## m/s^2 over a planet; more than real, to suit the speeds
const DRAG := 0.6 ## of the air, share of the speed per second
const COOK_OFF := 0.8 ## seconds until the core blows up at the latest
const LASTS := 16.0 ## seconds until nothing is left of it
const FADE := 1.5 ## the last of them, in which the pieces shrink away
const WATCHED := 6.0 ## longer than the camera ever stays with one while a match goes on
const REST := 0.5 ## seconds a piece must lie still before it stays where it is
const HOT := 2.6 ## how bright torn edges are at first
const TORN := Color(1.0, 0.50, 0.12)
const INSIDE := Color(0.10, 0.085, 0.085)

class Chunk:
	var node: MeshInstance3D
	var body: FlightModel ## only its place and speed are used, to bounce off the map
	var spin: Vector3 ## radians per second
	var turn := Quaternion.IDENTITY
	var fire := 0.0 ## how much it burns, 0 to 1
	var owed := 0.0
	var still := 0.0 ## seconds it has been lying on the ground
	var noise_left := 0.0 ## before it may be heard again

static var _cuts := {} ## ship and skin -> Array of [mesh, middle, radius]

var pieces: Array[Chunk] = []
var core: Chunk ## the middle of the hull, which the camera follows
var age := 0.0
var cooked := false
var hole: Arena.Well ## the black hole that swallowed the middle of it
var _effects: Effects
var _arena: Arena
var _land: Surface
var _size: float
var _material: ShaderMaterial
var _clatter: Callable ## (sound, place, pitch)


func _init(ship: Fighter, skin: Dictionary, arena: Arena, effects: Effects, clatter: Callable) -> void:
	_arena = arena
	_land = arena as Surface
	_effects = effects
	_clatter = clatter
	_size = ship.stats.collision_radius
	_material = Style.hull(0.2, Color.WHITE, 6.0, HOT)
	Skins.polish(_material, skin)
	var place := Transform3D(Basis(ship.flight.rotation), ship.flight.position)
	for cut: Array in cuts(ship.stats, skin):
		var piece := _add(cut[0], place * (cut[1] as Vector3), place.basis, ship.flight.velocity, cut[2])
		if core == null:
			core = piece # the first cut is the middle
			core.fire = 1.0
			piece.body.velocity = ship.flight.velocity * 0.82 + _up() * 9.0
			piece.spin = Vector3(randf_range(-1, 1), randf_range(-1, 1), randf_range(-1, 1)).normalized() * 3.6
		else:
			piece.fire = randf_range(0.35, 0.8) if randf() < 0.65 else 0.0
	for slot in ship.guns.size(): # guns break off whole
		var gun: Vector3 = ship.stats.gun_slots[slot]
		var at := place * (gun + Vector3(0, 0, 2.4))
		_add(ShipModel.gun_mesh(ship.guns[slot]), at, place.basis, ship.flight.velocity, 0.8)


func _add(mesh: Mesh, at: Vector3, basis: Basis, drift: Vector3, radius: float) -> Chunk:
	var piece := Chunk.new()
	piece.node = MeshInstance3D.new()
	piece.node.mesh = mesh
	piece.node.material_override = _material
	add_child(piece.node)
	var stats := ShipStats.new()
	stats.collision_radius = radius
	stats.shape = ShipShape.ball(radius)
	piece.body = FlightModel.new(stats)
	piece.body.position = at
	var middle := core.body.position if core else at
	var out := (at - middle).normalized() if at.distance_to(middle) > 0.1 else Vector3.UP
	piece.body.velocity = drift * randf_range(0.5, 1.0) + out * randf_range(10.0, 34.0) + _up() * randf_range(0.0, 26.0)
	piece.spin = Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 5.0
	piece.turn = basis.get_rotation_quaternion()
	piece.node.transform = Transform3D(basis, at)
	pieces.append(piece)
	return piece


func shift(by: Vector3) -> void:
	for piece in pieces:
		piece.body.position += by
		piece.node.position += by


func _up() -> Vector3:
	return Vector3.UP if _land else Vector3.ZERO


## Makes room for newer ones, unless the camera may still be on it.
func leave_early() -> void:
	if age > WATCHED:
		age = maxf(age, LASTS - FADE)


func animate(dt: float) -> void:
	age += dt
	_material.set_shader_parameter("glow", 0.25 + HOT * exp(-age * 0.9))
	for piece in pieces:
		if piece.still < REST:
			_move(piece, dt)
		_burn(piece, dt)
		if age > LASTS - FADE:
			piece.node.scale = Vector3.ONE * clampf((LASTS - age) / FADE, 0.01, 1.0)
	var still := _land != null and age > 0.5 and core.body.velocity.length() < 22.0
	if hole:
		cooked = true # nobody would see it
	if not cooked and dt > 0.0 and (age > COOK_OFF or still):
		_cook_off()


func _move(piece: Chunk, dt: float) -> void:
	var body := piece.body
	if _land:
		body.velocity.y -= GRAVITY * dt
		body.velocity *= exp(-DRAG * dt)
	body.velocity += _arena.pull(body.position) * dt
	body.position += body.velocity * dt
	var into := _arena.swallows(body.position)
	if into:
		body.velocity = Vector3.ZERO
		piece.fire = 0.0
		piece.node.visible = false
		if piece == core:
			hole = into
		return
	piece.noise_left -= dt
	var lying := false
	var before := body.velocity
	var impact := _arena.collide(body, dt)
	if impact > 0.0 and dt > 0.0:
		var normal := (body.velocity - before).normalized()
		# Scraping slows it and sets it rolling along the ground.
		body.velocity *= exp(-1.5 * dt)
		var speed := body.velocity.length()
		var roll := normal.cross(body.velocity) / maxf(body.stats.collision_radius, 1.0) * 0.5
		piece.spin = piece.spin.lerp(roll.limit_length(11.0), minf(impact * 0.06, 0.8))
		if impact > 6.0:
			var foot := body.position - normal * body.stats.collision_radius
			_effects.sparks(foot, body.velocity * 0.7, Color(1.0, 0.75, 0.35), clampi(int(impact * 0.2), 2, 9), 26.0, 0.34, 0.6)
			if _land:
				_effects.throw_dust(_land, foot, body.velocity * 0.3, clampi(int(impact * 0.12), 1, 5), body.stats.collision_radius)
			if piece.noise_left <= 0.0:
				piece.noise_left = 0.3
				_clatter.call("impact" if impact > 30.0 else "hull_hit", body.position, randf_range(0.6, 0.95))
		if _land and speed < 3.0:
			body.velocity = Vector3.ZERO
			piece.spin *= exp(-8.0 * dt)
			lying = true
	piece.still = piece.still + dt if lying else 0.0
	if piece.spin.length_squared() > 0.0001:
		piece.turn = (Quaternion(piece.spin.normalized(), piece.spin.length() * dt) * piece.turn).normalized()
	piece.node.transform = Transform3D(Basis(piece.turn), body.position)


func _burn(piece: Chunk, dt: float) -> void:
	var body := piece.body
	if piece.fire > 0.05:
		# Closer together the faster it goes, so that the trail stays whole
		piece.owed += (16.0 + minf(body.velocity.length() * 0.5, 64.0)) * dt
		while piece.owed >= 1.0:
			piece.owed -= 1.0
			var back := -body.velocity * dt * randf()
			_effects.trail(body.position + back, body.velocity, piece.fire * body.stats.collision_radius * (1.7 if body.velocity.length() < 12.0 else 1.0), _land != null)
		piece.fire *= exp(-(0.12 if piece == core else 0.32) * dt)


## The engine core goes: a second, larger ball of fire that throws the rest about.
func _cook_off() -> void:
	cooked = true
	var at := core.body.position
	_effects.blast(at, core.body.velocity * 0.35, _size * 1.25, _land)
	_clatter.call("explosion", at, 0.8)
	core.fire = 1.0
	core.body.velocity *= 0.25
	for piece in pieces:
		var away := piece.body.position - at
		if away.length() < 70.0:
			piece.still = 0.0
			piece.body.velocity += (away.normalized() + _up() * 0.8) * randf_range(16.0, 42.0) * (0.4 if piece == core else 1.0)
			piece.spin += Vector3(randfn(0, 1), randfn(0, 1), randfn(0, 1)) * 3.0


# Cutting up the hull ------------------------------------------------------------------

## The pieces of a ship, the middle first. Worked out once, before they are needed.
static func cuts(stats: ShipStats, skin: Dictionary) -> Array:
	var key := "%s %s" % [stats.id, skin.id]
	if not _cuts.has(key):
		if _cuts.size() >= 24: # players try many colours
			_cuts.erase(_cuts.keys()[0])
		_cuts[key] = _cut_up(ShipModel.hull_of(stats, skin), _seeds(stats))
	return _cuts[key]


## Every part of the hull belongs to the nearest of these.
static func _seeds(stats: ShipStats) -> PackedVector3Array:
	var body: AABB = stats.bulk[0]
	var wing: AABB = stats.bulk[1]
	var out := PackedVector3Array()
	for z: float in [0.52, 0.10, 0.29]:
		out.append(Vector3(0, 0.1, body.position.z + body.size.z * z))
	out[1].x = 0.35
	var tail := body.position.z + body.size.z * 0.86
	var middle := wing.get_center().z
	for side: float in [-1.0, 1.0]:
		out.append(Vector3(side * wing.end.x * 0.26, side * 0.3, tail)) # engines
		out.append(Vector3(side * wing.end.x * 0.50, 0.0, middle + side * 0.6))
		out.append(Vector3(side * wing.end.x * 0.88, 0.0, middle - side * 0.4))
		out.append(Vector3(side * wing.end.x * 0.28, body.end.y + 0.8, tail + 0.5)) # fins
	return out


static func _cut_up(mesh: ArrayMesh, seeds: PackedVector3Array) -> Array:
	var arrays := mesh.surface_get_arrays(0)
	var points: PackedVector3Array = arrays[Mesh.ARRAY_VERTEX]
	var normals: PackedVector3Array = arrays[Mesh.ARRAY_NORMAL]
	var colors: PackedColorArray = arrays[Mesh.ARRAY_COLOR]
	var shells: Array[Shell] = []
	for s in seeds.size():
		shells.append(Shell.new())
	for i in range(0, points.size(), 3):
		var owners := [_nearest(points[i], seeds), _nearest(points[i + 1], seeds), _nearest(points[i + 2], seeds)]
		var whole := PackedVector3Array([points[i], points[i + 1], points[i + 2]])
		if owners[0] == owners[1] and owners[1] == owners[2]:
			shells[owners[0]].add(whole, normals[i], colors[i], seeds[owners[0]], [])
			continue
		for s in seeds.size():
			var shape := whole
			var walls: Array[Plane] = []
			for other in seeds.size():
				if other == s:
					continue
				var wall := Plane((seeds[other] - seeds[s]).normalized(), (seeds[s] + seeds[other]) * 0.5)
				var kept := _behind(shape, wall)
				if kept != shape:
					walls.append(wall)
				shape = kept
				if shape.size() < 3:
					break
			if shape.size() >= 3:
				shells[s].add(shape, normals[i], colors[i], seeds[s], walls)
	var out := []
	for shell in shells:
		if shell.points.size() > 0:
			out.append(shell.finish())
	return out


static func _nearest(p: Vector3, seeds: PackedVector3Array) -> int:
	var best := 0
	for s in seeds.size():
		if p.distance_squared_to(seeds[s]) < p.distance_squared_to(seeds[best]):
			best = s
	return best


static func _behind(shape: PackedVector3Array, wall: Plane) -> PackedVector3Array:
	var out := PackedVector3Array()
	for i in shape.size():
		var p := shape[i]
		var q := shape[(i + 1) % shape.size()]
		var dp := wall.distance_to(p)
		var dq := wall.distance_to(q)
		if dp <= 0.0:
			out.append(p)
		if dp * dq < 0.0:
			out.append(p.lerp(q, dp / (dp - dq)))
	return out


## The mesh of one piece: the painted outside, a burnt inside, and glowing torn edges.
class Shell:
	var points := PackedVector3Array()
	var normals := PackedVector3Array()
	var colors := PackedColorArray()

	func add(shape: PackedVector3Array, normal: Vector3, color: Color, inside: Vector3, walls: Array) -> void:
		var soot := color
		if color.a > 0.5: # lights go out, paint is singed
			soot = color.darkened(randf_range(0.0, 0.25) if walls.is_empty() else randf_range(0.35, 0.7))
		else:
			soot = Color(color.darkened(0.8), 1.0)
		var back := PackedVector3Array()
		for p in shape:
			back.append(p - normal * 0.06)
		back.reverse()
		_fan(shape, normal, soot)
		_fan(back, -normal, INSIDE)
		for i in shape.size():
			var p := shape[i]
			var q := shape[(i + 1) % shape.size()]
			for wall: Plane in walls:
				if absf(wall.distance_to(p)) < 0.001 and absf(wall.distance_to(q)) < 0.001 and p.distance_to(q) > 0.05:
					# A ragged lip bent inwards along the cut, seen from both sides
					var deep := (inside - (p + q) * 0.5).slide(wall.normal).normalized() * randf_range(0.15, 0.5) + wall.normal * randf_range(-0.1, 0.35)
					var lip := PackedVector3Array([p, q, (p + q) * 0.5 + deep])
					_fan(lip, wall.normal, Color(TORN, 0.0))
					lip.reverse()
					_fan(lip, -wall.normal, Color(TORN, 0.0))
					break

	func _fan(shape: PackedVector3Array, normal: Vector3, color: Color) -> void:
		for i in range(1, shape.size() - 1):
			for p: Vector3 in [shape[0], shape[i], shape[i + 1]]:
				points.append(p)
				normals.append(normal)
				colors.append(color)

	func finish() -> Array:
		var box := AABB(points[0], Vector3.ZERO)
		for p in points:
			box = box.expand(p)
		var middle := box.get_center()
		for i in points.size():
			points[i] -= middle
		var arrays := []
		arrays.resize(Mesh.ARRAY_MAX)
		arrays[Mesh.ARRAY_VERTEX] = points
		arrays[Mesh.ARRAY_NORMAL] = normals
		arrays[Mesh.ARRAY_COLOR] = colors
		var mesh := ArrayMesh.new()
		mesh.add_surface_from_arrays(Mesh.PRIMITIVE_TRIANGLES, arrays)
		# Between the longest and the shortest way across, so it neither floats nor sinks far
		var across := [box.size.x, box.size.y, box.size.z]
		across.sort()
		return [mesh, middle, maxf((across[0] * 0.5 + across[1]) * 0.3, 0.5)]
